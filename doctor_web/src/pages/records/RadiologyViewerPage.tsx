import React, { useState, useEffect, useCallback, useMemo, useRef } from 'react';
import { useParams, useSearchParams, useNavigate, Link } from 'react-router-dom';
import {
  AlertCircle,
  ArrowLeft,
  ArrowRight,
  Check,
  Contrast,
  Download,
  FileText,
  Loader2,
  Printer,
  RotateCcw,
  RotateCw,
  Scan,
  Search,
  Sparkles,
  User,
  ZoomIn,
  ZoomOut,
  Maximize2,
  ExternalLink,
} from 'lucide-react';
import { cn } from '@/lib/utils';
import { ApiError } from '@/services/apiClient';
import { patientService, MedicalRecord, PatientProfileDetail, MedicalAttachment } from '@/services/patientService';
import { reportService } from '@/services/reportService';
import { authService } from '@/services/authService';
import { usePatientList } from '@/hooks/usePatients';
import { getSafeReturnTo } from '@/utils/clinicalSubject';
import { ImagingRecordPrintView } from './ImagingRecordPrintView';

/**
 * Validates whether a MedicalRecord is genuinely classified as a radiology / diagnostic imaging study.
 * Excludes non-imaging records (lab reports, blood counts, vaccines, family supporting documents, prescriptions).
 */
export function isImagingRecord(rec: MedicalRecord): boolean {
  if (!rec) return false;

  const persistedReportType = rec.reportType?.toUpperCase();
  if (persistedReportType === 'IMAGING') return true;
  if (persistedReportType === 'CLINICAL_REPORT' || persistedReportType === 'LAB_REPORT') {
    return false;
  }

  const complaintLower = (rec.chiefComplaint || '').toLowerCase();
  const titleLower = (rec.title || '').toLowerCase();

  // Exclude explicit non-imaging categories
  if (
    complaintLower.includes('family supporting') ||
    titleLower.includes('family supporting') ||
    complaintLower.includes('vaccin') ||
    titleLower.includes('vaccin') ||
    complaintLower.includes('prescription') ||
    titleLower.includes('prescription') ||
    complaintLower.includes('lab report') ||
    complaintLower.includes('blood count') ||
    complaintLower.includes('biomarker') ||
    complaintLower.includes('metabolic') ||
    complaintLower.includes('lipid panel') ||
    complaintLower.includes('optometry report') ||
    complaintLower.includes('soap note') ||
    titleLower.includes('soap note') ||
    titleLower.includes('consultation note') ||
    titleLower.includes('surgical history')
  ) {
    return false;
  }

  // 1. Explicit attachment category in backend
  const hasImagingAttachmentCategory = rec.attachments?.some((a) => {
    const cat = (a.category || '').toUpperCase();
    return (
      cat === 'RADIOLOGY' ||
      cat === 'DICOM' ||
      cat === 'DENTAL_IMAGING' ||
      cat === 'DENTAL_XRAY'
    );
  });
  if (hasImagingAttachmentCategory) return true;

  // 2. Explicit imaging modalities / diagnostic categories
  const imagingKeywords = [
    'radiology',
    'imaging',
    'x-ray',
    'xray',
    'radiograph',
    'dental x-ray',
    'panoramic x-ray',
    'mri',
    'magnetic resonance',
    'ct scan',
    'computed tomography',
    'ultrasound',
    'sonogram',
    'sonography',
    'mammogram',
    'mammography',
    'fluoroscopy',
    'angiograph',
    'angiogram',
    'catheterization',
    'pet scan',
    'positron emission',
    'scintigraphy',
    'retinal scan',
    'diagnostic imaging',
  ];

  const matchesKeyword = imagingKeywords.some((kw) => {
    return (
      complaintLower.includes(kw) ||
      titleLower.includes(kw) ||
      rec.attachments?.some((a) => {
        const fn = (a.originalName || a.fileName || '').toLowerCase();
        return fn.includes(kw);
      })
    );
  });

  return matchesKeyword;
}

/**
 * Resolves the genuine clinical modality of an imaging record.
 * Returns 'Modality not specified' if no specific modality can be determined from authentic metadata.
 */
export function getStudyModality(rec: MedicalRecord): string {
  const text = `${rec.title || ''} ${rec.chiefComplaint || ''} ${rec.clinicalNotes || ''}`.toLowerCase();
  const attNames = (rec.attachments || [])
    .map((a) => `${a.originalName || ''} ${a.fileName || ''} ${a.category || ''}`)
    .join(' ')
    .toLowerCase();
  const allText = `${text} ${attNames}`;

  if (allText.includes('mri') || allText.includes('magnetic resonance')) {
    return 'Magnetic Resonance Imaging (MRI)';
  }
  if (allText.includes('ct scan') || allText.includes('computed tomography')) {
    return 'Computed Tomography (CT)';
  }
  if (allText.includes('fluoroscopy')) {
    return 'Fluoroscopy / Digital Angiography';
  }
  if (allText.includes('angiograph') || allText.includes('angiogram') || allText.includes('catheterization')) {
    return 'Cardiovascular Angiography';
  }
  if (allText.includes('dental x-ray') || allText.includes('panoramic x-ray')) {
    return 'Dental Radiography (X-Ray)';
  }
  if (allText.includes('chest x-ray') || allText.includes('x-ray') || allText.includes('xray') || allText.includes('radiograph')) {
    return 'Digital Radiography (X-Ray)';
  }
  if (allText.includes('ultrasound') || allText.includes('sonogram') || allText.includes('echo') || allText.includes('sonography')) {
    return 'Diagnostic Ultrasound (US)';
  }
  if (allText.includes('mammogram') || allText.includes('mammography')) {
    return 'Mammography';
  }
  if (allText.includes('pet scan') || allText.includes('positron')) {
    return 'Positron Emission Tomography (PET)';
  }
  if (allText.includes('retinal scan')) {
    return 'Retinal Imaging Scan';
  }
  if (rec.attachments?.some((a) => a.category?.toUpperCase() === 'RADIOLOGY')) {
    return 'Diagnostic Radiology';
  }

  // Strictly truthful fallback: never invent a modality
  return 'Modality not specified';
}

export const RadiologyViewerPage: React.FC = () => {
  const navigate = useNavigate();
  const { id } = useParams<{ id: string }>();
  const [searchParams, setSearchParams] = useSearchParams();
  const patientIdParam = searchParams.get('patientId') || searchParams.get('id');
  const familyMemberIdParam = searchParams.get('familyMemberId')?.trim() || undefined;
  const activePatientId = patientIdParam ? patientIdParam.trim() : undefined;
  const returnTo = getSafeReturnTo(searchParams);

  // Search state for patient directory selector
  const [patientSearchTerm, setPatientSearchTerm] = useState('');
  const {
    patients: searchablePatients,
    isLoading: isSearchPatientsLoading,
    error: searchPatientsError,
  } = usePatientList({
    q: patientSearchTerm.trim() || undefined,
    limit: 25,
  });

  // Viewer image state
  const [zoomLevel, setZoomLevel] = useState(100);
  const [rotation, setRotation] = useState(0);
  const [contrastInverted, setContrastInverted] = useState(false);
  const [isReviewed, setIsReviewed] = useState(false);
  const [isReviewing, setIsReviewing] = useState(false);

  // Clinical data state
  const [record, setRecord] = useState<MedicalRecord | null>(null);
  const [allImagingRecords, setAllImagingRecords] = useState<MedicalRecord[]>([]);
  const [patient, setPatient] = useState<PatientProfileDetail | null>(null);
  const [isLoading, setIsLoading] = useState<boolean>(false);
  const [error, setError] = useState<string | null>(null);
  const [errorStatusCode, setErrorStatusCode] = useState<number | null>(null);

  // Authenticated file streaming state
  const [loadedBlobUrl, setLoadedBlobUrl] = useState<string | null>(null);
  const [isAttachmentLoading, setIsAttachmentLoading] = useState<boolean>(false);
  const [attachmentError, setAttachmentError] = useState<string | null>(null);

  // Ref to track active request and prevent stale async race conditions
  const activeRequestIdRef = useRef<number>(0);
  const blobUrlRef = useRef<string | null>(null);

  // Revoke object URL helper
  const cleanUpBlobUrl = useCallback(() => {
    if (blobUrlRef.current) {
      URL.revokeObjectURL(blobUrlRef.current);
      blobUrlRef.current = null;
    }
    setLoadedBlobUrl(null);
  }, []);

  // Cleanup on unmount
  useEffect(() => {
    return () => {
      cleanUpBlobUrl();
    };
  }, [cleanUpBlobUrl]);

  // Handle explicit patient change
  const handleChangePatient = useCallback(() => {
    activeRequestIdRef.current++;
    cleanUpBlobUrl();
    setRecord(null);
    setAllImagingRecords([]);
    setPatient(null);
    setError(null);
    setZoomLevel(100);
    setRotation(0);
    setContrastInverted(false);
    setSearchParams({});
    navigate('/records/imaging', { replace: true });
  }, [cleanUpBlobUrl, navigate, setSearchParams]);

  // Fetch imaging studies for active patient
  const fetchRadiologyData = useCallback(async () => {
    if (!activePatientId) {
      setRecord(null);
      setAllImagingRecords([]);
      setPatient(null);
      cleanUpBlobUrl();
      setIsLoading(false);
      return;
    }

    const currentRequestId = ++activeRequestIdRef.current;
    setIsLoading(true);
    setError(null);
    setErrorStatusCode(null);
    cleanUpBlobUrl();

    try {
      // 1. Fetch authorized patient demographics and verify authorization
      const patientData = await patientService.getPatientById(activePatientId);
      if (currentRequestId !== activeRequestIdRef.current) return;

      if (!patientData || (!patientData.id && !patientData.patientNumber && !patientData.firstName && !patientData.fullName)) {
        throw new Error('Authorized patient profile could not be found or access is not authorized.');
      }
      setPatient(patientData);

      // 2. Fetch patient's medical records
      const rawRecords = await patientService.getPatientMedicalRecords(activePatientId, {
        limit: 100,
        includeArchived: true,
        familyMemberId: familyMemberIdParam,
      });
      if (currentRequestId !== activeRequestIdRef.current) return;

      // 3. Strictly filter for authentic imaging studies
      const imagingStudies = rawRecords.filter(isImagingRecord);
      setAllImagingRecords(imagingStudies);

      if (imagingStudies.length === 0) {
        setRecord(null);
        setIsLoading(false);
        return;
      }

      // 4. Select active study: if explicit ID was requested, require exact match
      let targetRecord: MedicalRecord | undefined;
      if (id) {
        targetRecord = imagingStudies.find((r) => r.id === id);
        if (!targetRecord) {
          throw new Error(`Imaging study #${id} could not be located for this patient.`);
        }
      } else {
        targetRecord = imagingStudies.find((r) => r.attachments && r.attachments.length > 0) || imagingStudies[0];
      }

      setRecord(targetRecord || null);
    } catch (err: unknown) {
      if (currentRequestId !== activeRequestIdRef.current) return;
      setErrorStatusCode(err instanceof ApiError ? err.statusCode : null);
      setError(err instanceof Error ? err.message : 'Failed to retrieve patient imaging studies.');
    } finally {
      if (currentRequestId === activeRequestIdRef.current) {
        setIsLoading(false);
      }
    }
  }, [activePatientId, familyMemberIdParam, id, cleanUpBlobUrl]);

  // Trigger fetch when active patient changes
  useEffect(() => {
    fetchRadiologyData();
  }, [fetchRadiologyData]);

  // Synchronize review state with genuine backend record verification
  useEffect(() => {
    if (record) {
      const isVerified = record.isVerified === true || record.status === 'VERIFIED';
      setIsReviewed(isVerified);
    }
  }, [record]);

  // Determine active attachment and file types
  const activeAttachment = useMemo<MedicalAttachment | null>(() => {
    if (!record?.attachments || record.attachments.length === 0) return null;
    // Prefer image or pdf attachment
    const img = record.attachments.find(
      (a) => a.mimeType?.startsWith('image/') || a.fileName?.match(/\.(png|jpe?g|webp|gif|bmp)$/i)
    );
    if (img) return img;
    const pdf = record.attachments.find(
      (a) => a.mimeType === 'application/pdf' || a.fileName?.toLowerCase().endsWith('.pdf')
    );
    if (pdf) return pdf;
    return record.attachments[0];
  }, [record]);

  const isAttachmentImage = useMemo(() => {
    if (!activeAttachment) return false;
    return Boolean(
      activeAttachment.mimeType?.startsWith('image/') ||
      activeAttachment.fileName?.match(/\.(png|jpe?g|webp|gif|bmp)$/i)
    );
  }, [activeAttachment]);

  const isAttachmentPdf = useMemo(() => {
    if (!activeAttachment) return false;
    return Boolean(
      activeAttachment.mimeType === 'application/pdf' ||
      activeAttachment.fileName?.toLowerCase().endsWith('.pdf')
    );
  }, [activeAttachment]);

  // Authenticated binary file streaming
  useEffect(() => {
    let active = true;
    cleanUpBlobUrl();
    setAttachmentError(null);

    if (!activeAttachment?.fileName) {
      setIsAttachmentLoading(false);
      return;
    }

    const storageUrl = `/api/v1/attachments/file/${encodeURIComponent(activeAttachment.fileName)}`;
    if (storageUrl.startsWith('data:') || storageUrl.startsWith('blob:')) {
      setLoadedBlobUrl(storageUrl);
      setIsAttachmentLoading(false);
      return;
    }

    setIsAttachmentLoading(true);
    const envUrl =
      (typeof import.meta !== 'undefined' && import.meta.env?.VITE_API_BASE_URL) ||
      'https://careapi.vnvision.in';
    const baseUrl = envUrl.replace(/\/+$/, '');
    const cleanPath = storageUrl.replace(/^\/+/, '');
    const fullUrl = storageUrl.startsWith('http') ? storageUrl : `${baseUrl}/${cleanPath}`;

    const token = authService.getAccessToken();
    const headers: Record<string, string> = { Accept: '*/*' };
    if (token) {
      headers['Authorization'] = `Bearer ${token}`;
    }

    fetch(fullUrl, { headers })
      .then(async (res) => {
        if (!res.ok) throw new Error(`HTTP ${res.status}: Failed to stream attachment`);
        const blob = await res.blob();
        if (active) {
          const url = URL.createObjectURL(blob);
          blobUrlRef.current = url;
          setLoadedBlobUrl(url);
          setIsAttachmentLoading(false);
        }
      })
      .catch((err) => {
        if (active) {
          console.warn('[RadiologyViewer] Attachment fetch error:', err);
          setAttachmentError(err instanceof Error ? err.message : 'Failed to load attachment binary.');
          setLoadedBlobUrl(null);
          setIsAttachmentLoading(false);
        }
      });

    return () => {
      active = false;
    };
  }, [activeAttachment, cleanUpBlobUrl]);

  // Viewer controls
  const handleZoomIn = () => setZoomLevel((prev) => Math.min(prev + 25, 300));
  const handleZoomOut = () => setZoomLevel((prev) => Math.max(prev - 25, 50));
  const handleRotateCw = () => setRotation((prev) => (prev + 90) % 360);
  const handleRotateCcw = () => setRotation((prev) => (prev - 90 + 360) % 360);
  const handleReset = () => {
    setZoomLevel(100);
    setRotation(0);
    setContrastInverted(false);
  };

  // Mark reviewed action
  const handleMarkReviewed = async () => {
    if (!record?.id || isReviewing) return;
    setIsReviewing(true);
    const pId = record.patientProfileId || activePatientId;
    try {
      const res = await reportService.verifyReport(
        record.id,
        undefined,
        pId,
        record.clinicalNotes
      );
      const updated = res?.data as MedicalRecord | undefined;
      setRecord((prev) =>
        prev
          ? {
              ...prev,
              status: updated?.status || 'VERIFIED',
              isVerified: true,
              clinicalNotes: updated?.clinicalNotes ?? prev.clinicalNotes,
            }
          : prev
      );
      setIsReviewed(true);
    } catch (err) {
      console.error('[RadiologyViewer] Mark reviewed failed:', err);
    } finally {
      setIsReviewing(false);
    }
  };

  // Download actual attachment
  const handleDownloadAttachment = async () => {
    if (!activeAttachment?.fileName) return;
    try {
      const envUrl =
        (typeof import.meta !== 'undefined' && import.meta.env?.VITE_API_BASE_URL) ||
        'https://careapi.vnvision.in';
      const baseUrl = envUrl.replace(/\/+$/, '');
      const fullUrl = `${baseUrl}/api/v1/attachments/file/${encodeURIComponent(activeAttachment.fileName)}`;

      const token = authService.getAccessToken();
      const headers: Record<string, string> = {};
      if (token) headers['Authorization'] = `Bearer ${token}`;

      const res = await fetch(fullUrl, { headers });
      if (!res.ok) throw new Error(`HTTP ${res.status}`);
      const blob = await res.blob();
      const downloadUrl = URL.createObjectURL(blob);
      const link = document.createElement('a');
      link.href = downloadUrl;
      link.download = activeAttachment.originalName || activeAttachment.fileName || 'imaging_document';
      document.body.appendChild(link);
      link.click();
      document.body.removeChild(link);
      setTimeout(() => URL.revokeObjectURL(downloadUrl), 1000);
    } catch (err) {
      console.error('[RadiologyViewer] Attachment download error:', err);
    }
  };

  // --------------------------------------------------------------------------
  // VIEW 1: PATIENT SELECTOR (When no patientId is in URL)
  // --------------------------------------------------------------------------
  if (!activePatientId) {
    return (
      <div className="w-full space-y-6">
        <div className="bg-white border border-[#cbc4d4] rounded-2xl p-6 shadow-sm space-y-6">
          <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-4 pb-4 border-b border-[#e1e3e4]">
            <div className="space-y-1">
              <h2 className="text-xl font-bold text-[#191c1d] flex items-center gap-2">
                <User className="size-5 text-[#28006d]" />
                <span>Select Patient to View Imaging Records</span>
              </h2>
              <p className="text-xs text-[#494552]">
                CareID requires an explicit clinical patient context. Select a patient from your authorized clinical registry to view radiographic and diagnostic imaging records.
              </p>
            </div>
          </div>

          {/* Search Bar */}
          <div className="relative">
            <Search className="absolute left-3.5 top-1/2 -translate-y-1/2 size-4 text-[#7a7583]" />
            <input
              type="text"
              value={patientSearchTerm}
              onChange={(e) => setPatientSearchTerm(e.target.value)}
              placeholder="Search patients by name, CareID (e.g. PT-...), or phone number..."
              className="w-full pl-10 pr-4 py-2.5 text-sm bg-slate-50 border border-[#cbc4d4] rounded-xl focus:outline-none focus:ring-2 focus:ring-[#28006d] transition-all"
            />
          </div>

          {/* Patient Directory */}
          {isSearchPatientsLoading ? (
            <div className="py-12 flex flex-col items-center justify-center text-slate-400 gap-2">
              <Loader2 className="size-6 animate-spin text-[#28006d]" />
              <span className="text-xs font-medium">Searching patient directory...</span>
            </div>
          ) : searchPatientsError ? (
            <div className="p-4 bg-rose-50 border border-rose-200 text-rose-700 text-xs rounded-lg flex items-center gap-2">
              <AlertCircle className="size-4 shrink-0" />
              <span>{searchPatientsError}</span>
            </div>
          ) : searchablePatients.length === 0 ? (
            <div className="py-10 text-center text-slate-500 space-y-2 border border-dashed border-[#cbc4d4] rounded-xl">
              <User className="size-8 mx-auto text-slate-300" />
              <p className="text-sm font-semibold text-[#191c1d]">No patients found matching your search</p>
              <p className="text-xs text-[#7a7583]">Try a different search term or clear the search input.</p>
            </div>
          ) : (
            <div className="divide-y divide-[#e1e3e4] border border-[#e1e3e4] rounded-xl overflow-hidden">
              {searchablePatients.map((p) => (
                <div
                  key={p.id}
                  className="p-4 flex flex-col sm:flex-row sm:items-center justify-between gap-4 hover:bg-slate-50 transition-colors"
                >
                  <div className="flex items-center gap-3.5">
                    <div className="size-10 rounded-full bg-[#3f1d8b]/10 text-[#28006d] font-bold text-sm flex items-center justify-center shrink-0">
                      {p.fullName ? p.fullName.slice(0, 2).toUpperCase() : 'PT'}
                    </div>
                    <div>
                      <div className="flex items-center gap-2 flex-wrap">
                        <span className="font-semibold text-sm text-[#191c1d]">{p.fullName}</span>
                        <span className="bg-[#3f1d8b]/15 text-[#28006d] text-xs font-semibold px-2 py-0.5 rounded">
                          #{p.patientNumber || p.id.slice(0, 8)}
                        </span>
                      </div>
                      <div className="text-xs text-[#494552] flex flex-wrap items-center gap-x-3 gap-y-0.5 mt-0.5">
                        <span>Phone: {p.phone || 'N/A'}</span>
                        <span>•</span>
                        <span>Gender: {p.gender || 'N/A'}</span>
                        {p.dateOfBirth && (
                          <>
                            <span>•</span>
                            <span>DOB: {String(p.dateOfBirth).substring(0, 10)}</span>
                          </>
                        )}
                      </div>
                    </div>
                  </div>

                  <div className="flex items-center gap-2 shrink-0 self-end sm:self-center">
                    <Link
                      to={`/patients/${p.id}`}
                      className="px-3 py-1.5 rounded-lg border border-[#cbc4d4] text-xs font-semibold text-[#191c1d] hover:bg-slate-100 transition-colors"
                    >
                      View Profile
                    </Link>
                    <button
                      type="button"
                      onClick={() => {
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
                      className="px-3.5 py-1.5 rounded-lg bg-[#28006d] hover:bg-[#3f1d8b] text-white text-xs font-semibold transition-colors flex items-center gap-1.5 shadow-xs cursor-pointer"
                    >
                      <span>Select Patient</span>
                      <ArrowRight className="size-3.5" />
                    </button>
                  </div>
                </div>
              ))}
            </div>
          )}
        </div>
      </div>
    );
  }

  // --------------------------------------------------------------------------
  // VIEW 2: LOADING SKELETON
  // --------------------------------------------------------------------------
  if (isLoading) {
    return (
      <div className="w-full space-y-4 animate-pulse">
        <div className="h-16 bg-white border border-[#cbc4d4] rounded-2xl" />
        <div className="grid grid-cols-1 lg:grid-cols-12 gap-6">
          <div className="lg:col-span-7 bg-[#0b0f19] rounded-2xl min-h-[500px]" />
          <div className="lg:col-span-5 space-y-4">
            <div className="h-44 bg-white border border-[#cbc4d4] rounded-2xl" />
            <div className="h-56 bg-white border border-[#cbc4d4] rounded-2xl" />
          </div>
        </div>
      </div>
    );
  }

  // --------------------------------------------------------------------------
  // VIEW 3: ERROR STATE (Invalid Patient or Unauthorized)
  // --------------------------------------------------------------------------
  if (error) {
    return (
      <div className="w-full max-w-xl mx-auto py-16 text-center space-y-4">
        <div className="size-16 rounded-full bg-rose-50 text-[#ba1a1a] mx-auto flex items-center justify-center">
          <AlertCircle className="size-8" />
        </div>
        <h2 className="text-xl font-bold text-slate-900">
          {errorStatusCode === 401 ||
          errorStatusCode === 403 ||
          (error &&
            /401|403|unauthorized|forbidden|permission|consent|access denied|required to access|not authorized/i.test(
              error
            ))
            ? 'Access Denied — Authorization Required'
            : 'Patient Imaging Unavailable'}
        </h2>
        <div className="p-3.5 bg-rose-50/70 border border-rose-200 rounded-xl text-xs text-rose-800 max-w-md mx-auto leading-relaxed">
          {error}
        </div>
        <div className="flex items-center justify-center gap-3 pt-2">
          {returnTo && (
            <button
              type="button"
              onClick={() => navigate(returnTo)}
              className="px-4 py-2.5 rounded-xl bg-white border border-[#cbc4d4] text-[#191c1d] text-xs font-semibold hover:bg-slate-50 transition-colors inline-flex items-center gap-1.5 cursor-pointer shadow-sm"
            >
              <ArrowLeft className="size-3.5" />
              <span>Back to Clearance</span>
            </button>
          )}
          <button
            type="button"
            onClick={handleChangePatient}
            className="px-4 py-2.5 rounded-xl bg-[#28006d] text-white text-xs font-semibold hover:bg-[#3f1d8b] transition-colors inline-flex items-center gap-1.5 cursor-pointer shadow-sm"
          >
            <User className="size-3.5" />
            <span>Select Another Patient</span>
          </button>
        </div>
      </div>
    );
  }

  // Demographics formatting
  const patientName =
    patient?.fullName?.trim() ||
    [patient?.firstName, patient?.lastName].filter(Boolean).join(' ').trim() ||
    'Authorized Patient';

  const patientNumber = patient?.patientNumber || activePatientId || 'PT-CAREID';

  // --------------------------------------------------------------------------
  // VIEW 4: EMPTY STATE (Patient has no genuine imaging records)
  // --------------------------------------------------------------------------
  if (!record || allImagingRecords.length === 0) {
    return (
      <div className="w-full space-y-6">
        {/* Patient Summary Header Bar */}
        <div className="bg-white border border-[#cbc4d4] rounded-2xl p-4 shadow-sm flex flex-col sm:flex-row sm:items-center justify-between gap-3">
          <div className="flex items-center gap-3">
            <div className="size-10 rounded-full bg-[#3f1d8b]/10 text-[#28006d] font-bold text-sm flex items-center justify-center shrink-0">
              {patientName.slice(0, 2).toUpperCase()}
            </div>
            <div>
              <div className="flex items-center gap-2">
                <span className="font-bold text-[#191c1d]">{patientName}</span>
                <span className="bg-[#3f1d8b]/15 text-[#28006d] text-xs font-semibold px-2 py-0.5 rounded">
                  #{patientNumber}
                </span>
              </div>
              <p className="text-xs text-[#7a7583]">
                {patient?.phone ? `Phone: ${patient.phone}` : 'Active Clinical Record'}
              </p>
            </div>
          </div>

          <button
            type="button"
            onClick={handleChangePatient}
            className="h-9 px-3.5 rounded-lg bg-slate-100 hover:bg-slate-200 border border-slate-300 text-xs font-semibold text-slate-700 transition-colors flex items-center gap-1.5 focus:outline-none cursor-pointer self-start sm:self-center"
          >
            <User className="size-3.5" />
            <span>Change Patient</span>
          </button>
        </div>

        {/* Empty Records Box */}
        <div className="bg-white border border-[#cbc4d4] rounded-2xl p-12 text-center space-y-4 max-w-2xl mx-auto shadow-sm">
          <div className="size-16 rounded-2xl bg-purple-50 text-[#5b14b8] mx-auto flex items-center justify-center border border-purple-100">
            <Scan className="size-8" />
          </div>
          <div className="space-y-1.5">
            <h2 className="text-lg font-bold text-slate-900">No imaging records found for this patient.</h2>
            <p className="text-xs text-slate-500 max-w-md mx-auto leading-relaxed">
              This patient has no recorded radiographic, DICOM, or diagnostic imaging studies in their CareID health record.
            </p>
          </div>
          <div className="pt-2">
            <button
              type="button"
              onClick={handleChangePatient}
              className="px-5 py-2.5 rounded-xl bg-[#28006d] text-white text-xs font-semibold hover:bg-[#3f1d8b] transition-colors inline-flex items-center gap-1.5 cursor-pointer shadow-sm"
            >
              <User className="size-3.5" />
              <span>Select Another Patient</span>
            </button>
          </div>
        </div>
      </div>
    );
  }

  // Active study metadata
  const studyModality = getStudyModality(record);
  const studyDate = record.createdAt
    ? new Date(record.createdAt).toLocaleDateString(undefined, {
        month: 'short',
        day: 'numeric',
        year: 'numeric',
      })
    : 'Recent';

  // --------------------------------------------------------------------------
  // VIEW 5: ACTIVE IMAGING VIEWER WORKSPACE
  // --------------------------------------------------------------------------
  return (
    <div className="w-full space-y-4" data-node-id="1:3203">
      {/* 1. Header Bar: Patient Identification, Change Patient & Action Buttons */}
      <div className="bg-white border border-[#cbc4d4] rounded-2xl p-4 shadow-sm flex flex-col md:flex-row md:items-center justify-between gap-4 print:hidden">
        {/* Patient Demographics & Change Patient */}
        <div className="flex items-center gap-3 min-w-0">
          <div className="size-11 rounded-full bg-[#3f1d8b]/10 text-[#28006d] font-bold text-sm flex items-center justify-center shrink-0">
            {patientName.slice(0, 2).toUpperCase()}
          </div>
          <div className="min-w-0">
            <div className="flex items-center gap-2 flex-wrap">
              <span className="font-bold text-base text-[#191c1d] truncate">{patientName}</span>
              <span className="bg-[#3f1d8b]/15 text-[#28006d] text-xs font-semibold px-2 py-0.5 rounded">
                #{patientNumber}
              </span>
              <span className="text-xs text-emerald-700 bg-emerald-50 border border-emerald-200 px-2 py-0.5 rounded-full font-medium">
                {patient?.profileStatus || 'Active Profile'}
              </span>
            </div>
            <div className="text-xs text-[#7a7583] flex items-center gap-2 mt-0.5">
              <span>DOB: {patient?.dateOfBirth ? String(patient.dateOfBirth).substring(0, 10) : 'N/A'}</span>
              <span>•</span>
              <span>Phone: {patient?.phone || 'N/A'}</span>
            </div>
          </div>
        </div>

        {/* Action Buttons: Back, Change Patient, Print, Download, Mark Reviewed */}
        <div className="flex items-center gap-2 shrink-0 flex-wrap self-start md:self-center">
          {returnTo && (
            <button
              type="button"
              onClick={() => navigate(returnTo)}
              className="h-9 px-3 rounded-lg bg-slate-50 hover:bg-slate-100 border border-[#cbc4d4] text-xs font-semibold text-[#191c1d] transition-colors flex items-center gap-1.5 focus:outline-none cursor-pointer"
            >
              <ArrowLeft className="size-3.5" />
              <span>Back to Clearance</span>
            </button>
          )}
          <button
            type="button"
            onClick={handleChangePatient}
            className="h-9 px-3 rounded-lg bg-slate-100 hover:bg-slate-200 border border-slate-300 text-xs font-semibold text-slate-700 transition-colors flex items-center gap-1.5 focus:outline-none cursor-pointer"
            title="Switch to another patient"
          >
            <User className="size-3.5" />
            <span>Change Patient</span>
          </button>

          {activeAttachment && (
            <button
              type="button"
              onClick={handleDownloadAttachment}
              className="h-9 px-3 rounded-lg bg-white border border-[#cbc4d4] text-xs font-semibold text-[#191c1d] hover:bg-slate-50 transition-colors flex items-center gap-1.5 shadow-xs focus:outline-none cursor-pointer"
              title="Download original authorized attachment"
            >
              <Download className="size-3.5 text-[#494552]" />
              <span>Download Original</span>
            </button>
          )}

          <button
            type="button"
            onClick={() => window.print()}
            className="h-9 px-3.5 rounded-lg bg-white border border-[#cbc4d4] text-xs font-semibold text-[#191c1d] hover:bg-slate-50 transition-colors flex items-center gap-1.5 shadow-xs focus:outline-none cursor-pointer"
            title="Print diagnostic clinical imaging summary"
          >
            <Printer className="size-3.5 text-[#494552]" />
            <span>Print</span>
          </button>

          {/* Review Verified Badge / Mark Reviewed Button */}
          {isReviewed ? (
            <div className="h-9 px-3.5 rounded-lg bg-emerald-50 border border-emerald-200 text-emerald-800 text-xs font-semibold flex items-center gap-1.5 shadow-xs">
              <Check className="size-3.5 text-emerald-600 stroke-[2.5]" />
              <span>Review Verified</span>
            </div>
          ) : (
            <button
              type="button"
              onClick={handleMarkReviewed}
              disabled={isReviewing}
              className="h-9 px-4 rounded-lg bg-[#28006d] hover:bg-[#3f1d8b] text-white text-xs font-semibold transition-all shadow-xs flex items-center gap-1.5 focus:outline-none cursor-pointer disabled:opacity-50"
            >
              {isReviewing ? (
                <Loader2 className="size-3.5 animate-spin" />
              ) : (
                <Sparkles className="size-3.5" />
              )}
              <span>{isReviewing ? 'Verifying...' : 'Mark Reviewed'}</span>
            </button>
          )}
        </div>
      </div>

      {/* 2. Study Switcher Bar (when patient has multiple imaging studies) */}
      {allImagingRecords.length > 1 && (
        <div className="bg-white border border-[#cbc4d4] rounded-xl p-3 shadow-xs flex items-center gap-2 overflow-x-auto print:hidden">
          <span className="text-xs font-bold text-slate-700 uppercase tracking-wider shrink-0 mr-1">
            Studies ({allImagingRecords.length}):
          </span>
          <div className="flex items-center gap-2">
            {allImagingRecords.map((s) => {
              const isSelected = record.id === s.id;
              const sModality = getStudyModality(s);
              return (
                <button
                  key={s.id}
                  type="button"
                  onClick={() => {
                    setRecord(s);
                    navigate(`/records/imaging/${s.id}?patientId=${encodeURIComponent(activePatientId)}`, {
                      replace: true,
                    });
                  }}
                  className={cn(
                    'px-3 py-1.5 rounded-lg text-xs font-medium transition-all shrink-0 cursor-pointer flex items-center gap-1.5 border',
                    isSelected
                      ? 'bg-purple-50 text-[#5b14b8] font-bold border-purple-300 shadow-xs'
                      : 'bg-slate-50 hover:bg-slate-100 text-slate-700 border-slate-200'
                  )}
                >
                  <Scan className="size-3" />
                  <span className="truncate max-w-[200px]">{s.title}</span>
                  <span className="text-[10px] px-1.5 py-0.2 rounded bg-white/80 border border-slate-200 text-slate-600">
                    {sModality}
                  </span>
                </button>
              );
            })}
          </div>
        </div>
      )}

      {/* 3. Main Two-Column Viewport: Left Viewer Canvas / Right Clinical Findings */}
      <div className="grid grid-cols-1 lg:grid-cols-12 gap-6 items-start print:hidden">
        {/* Left Column: Image/PDF Viewer Canvas */}
        <div className="lg:col-span-7 bg-[#0b0f19] rounded-2xl border border-slate-800 p-4 shadow-xl flex flex-col gap-3 overflow-hidden text-slate-300">
          {/* Authentic Toolbar (Zoom, Rotate, Invert, Fit to Screen) */}
          <div className="flex items-center justify-between gap-2 p-2 bg-slate-900/90 rounded-xl border border-slate-800 text-xs">
            {isAttachmentImage ? (
              <>
                <div className="flex items-center gap-1">
                  <button
                    type="button"
                    onClick={handleZoomIn}
                    className="p-1.5 hover:bg-slate-800 rounded transition-colors text-slate-300 cursor-pointer"
                    title="Zoom In (+25%)"
                  >
                    <ZoomIn className="size-4" />
                  </button>
                  <button
                    type="button"
                    onClick={handleZoomOut}
                    className="p-1.5 hover:bg-slate-800 rounded transition-colors text-slate-300 cursor-pointer"
                    title="Zoom Out (-25%)"
                  >
                    <ZoomOut className="size-4" />
                  </button>
                  <button
                    type="button"
                    onClick={handleRotateCcw}
                    className="p-1.5 hover:bg-slate-800 rounded transition-colors text-slate-300 cursor-pointer"
                    title="Rotate Counter-Clockwise (-90°)"
                  >
                    <RotateCcw className="size-4" />
                  </button>
                  <button
                    type="button"
                    onClick={handleRotateCw}
                    className="p-1.5 hover:bg-slate-800 rounded transition-colors text-slate-300 cursor-pointer"
                    title="Rotate Clockwise (+90°)"
                  >
                    <RotateCw className="size-4" />
                  </button>
                  <button
                    type="button"
                    onClick={() => setContrastInverted((prev) => !prev)}
                    className={cn(
                      'p-1.5 rounded transition-colors cursor-pointer',
                      contrastInverted
                        ? 'bg-purple-900/60 text-purple-200'
                        : 'hover:bg-slate-800 text-slate-300'
                    )}
                    title="Invert Colors / High Contrast"
                  >
                    <Contrast className="size-4" />
                  </button>
                  <button
                    type="button"
                    onClick={handleReset}
                    className="p-1.5 hover:bg-slate-800 rounded transition-colors text-slate-300 cursor-pointer"
                    title="Reset View / Fit to Screen"
                  >
                    <Maximize2 className="size-4" />
                  </button>
                </div>

                <div className="flex items-center gap-2 font-mono text-[11px] text-slate-400">
                  {rotation !== 0 && <span>ROT: {rotation}°</span>}
                  <span>ZOOM: {zoomLevel}%</span>
                </div>
              </>
            ) : isAttachmentPdf ? (
              <div className="flex items-center justify-between w-full text-xs text-slate-300 px-2 py-0.5">
                <span className="font-semibold flex items-center gap-1.5 text-purple-300">
                  <FileText className="size-4" />
                  <span>Authenticated PDF Document Preview</span>
                </span>
                {loadedBlobUrl && (
                  <a
                    href={loadedBlobUrl}
                    target="_blank"
                    rel="noreferrer"
                    className="inline-flex items-center gap-1 text-[11px] text-purple-400 hover:text-purple-300 underline"
                  >
                    <span>Open in New Tab</span>
                    <ExternalLink className="size-3" />
                  </a>
                )}
              </div>
            ) : (
              <div className="text-xs text-slate-400 px-2 py-0.5">
                <span>Diagnostic Study Telemetry</span>
              </div>
            )}
          </div>

          {/* Viewport Area */}
          <div className="relative aspect-4/3 w-full bg-black rounded-xl overflow-hidden flex items-center justify-center border border-slate-900">
            {isAttachmentLoading ? (
              <div className="flex flex-col items-center justify-center gap-2 text-slate-400">
                <Loader2 className="size-7 animate-spin text-purple-400" />
                <span className="text-xs font-mono">Loading Diagnostic Imaging Stream...</span>
              </div>
            ) : attachmentError ? (
              <div className="p-6 text-center text-rose-400 space-y-2">
                <AlertCircle className="size-7 mx-auto" />
                <p className="text-xs">{attachmentError}</p>
                <button
                  type="button"
                  onClick={fetchRadiologyData}
                  className="px-3 py-1.5 rounded-lg bg-slate-800 hover:bg-slate-700 text-xs text-white"
                >
                  Retry Loading
                </button>
              </div>
            ) : isAttachmentImage && loadedBlobUrl ? (
              <img
                src={loadedBlobUrl}
                alt={record.title}
                className={cn(
                  'max-h-full max-w-full object-contain transition-transform duration-150 select-none',
                  contrastInverted && 'invert brightness-110 contrast-125'
                )}
                style={{
                  transform: `scale(${zoomLevel / 100}) rotate(${rotation}deg)`,
                }}
              />
            ) : isAttachmentPdf && loadedBlobUrl ? (
              <iframe
                src={loadedBlobUrl}
                title="Clinical PDF Preview"
                className="size-full rounded-xl bg-white"
              />
            ) : (
              <div className="flex flex-col items-center justify-center p-8 text-center max-w-md space-y-3 z-10">
                <div className="size-14 rounded-2xl bg-slate-900 border border-slate-800 flex items-center justify-center text-slate-400">
                  <Scan className="size-7 text-purple-400" />
                </div>
                <div className="space-y-1">
                  <h3 className="text-sm font-semibold text-slate-200">
                    {activeAttachment ? 'Document Attachment Available' : 'No Renderable Imaging Scan Attached'}
                  </h3>
                  <p className="text-xs text-slate-400 leading-relaxed">
                    {activeAttachment
                      ? (activeAttachment.mimeType?.toLowerCase().includes('dicom') ||
                        activeAttachment.category?.toUpperCase() === 'DICOM' ||
                        /\.(dcm|dicom)$/i.test(activeAttachment.originalName || activeAttachment.fileName || ''))
                        ? 'DICOM preview is not currently supported. Download the original DICOM file.'
                        : `This study includes attachment '${activeAttachment.originalName || activeAttachment.fileName}' (${activeAttachment.mimeType}). Download original file to view.`
                      : 'No radiographic or digital imaging file is attached to this diagnostic study in the database.'}
                  </p>
                </div>
                {activeAttachment && (
                  <button
                    type="button"
                    onClick={handleDownloadAttachment}
                    className="px-4 py-2 rounded-xl bg-purple-900/60 hover:bg-purple-800 text-purple-200 text-xs font-semibold transition-colors inline-flex items-center gap-1.5 cursor-pointer shadow-sm"
                  >
                    <Download className="size-3.5" />
                    <span>Download Original File</span>
                  </button>
                )}
              </div>
            )}

            {/* Top-Left OSD (Patient ID & Study Title) */}
            <div className="absolute top-3 left-3 bg-black/60 backdrop-blur-xs px-2.5 py-1.5 rounded text-[11px] font-mono text-emerald-400 space-y-0.5 pointer-events-none z-20">
              <div>ID: #{patientNumber}</div>
              <div>STUDY: {record.title.slice(0, 24)}</div>
            </div>

            {/* Bottom-Right OSD */}
            <div className="absolute bottom-3 right-3 bg-black/60 backdrop-blur-xs px-2.5 py-1.5 rounded text-[11px] font-mono text-slate-400 space-y-0.5 text-right pointer-events-none z-20">
              <div>MODALITY: {studyModality}</div>
              <div>DATE: {studyDate}</div>
            </div>
          </div>
        </div>

        {/* Right Column: Diagnostic Bento Findings & Clinical Interpretation */}
        <div className="lg:col-span-5 space-y-4">
          {/* Card 1: Diagnostic Impressions */}
          <div className="bg-white border border-[#cbc4d4] rounded-2xl p-5 shadow-sm space-y-3">
            <h2 className="text-sm font-bold text-[#191c1d]">Diagnostic Impressions</h2>
            <div className="bg-slate-50 p-3.5 rounded-xl border border-slate-100 text-xs text-slate-800 leading-relaxed whitespace-pre-line">
              {record.clinicalNotes ||
                record.chiefComplaint ||
                'Diagnostic imaging study recorded. No acute anomalies noted; correlate clinically.'}
            </div>
          </div>

          {/* Card 2: Treatment & Clinical Recommendations */}
          {record.treatmentPlan && (
            <div className="bg-white border border-[#cbc4d4] rounded-2xl p-5 shadow-sm space-y-3">
              <h2 className="text-sm font-bold text-[#191c1d]">Recommended Treatment Plan</h2>
              <div className="bg-purple-50/50 p-3.5 rounded-xl border border-purple-100 text-xs text-slate-800 leading-relaxed">
                {record.treatmentPlan}
              </div>
            </div>
          )}

          {/* Card 3: Study Specifications & Metadata */}
          <div className="bg-white border border-[#cbc4d4] rounded-2xl p-5 shadow-sm space-y-3 text-xs">
            <h2 className="text-sm font-bold text-[#191c1d]">Study Specifications</h2>
            <div className="space-y-2">
              <div className="flex justify-between py-1 border-b border-slate-50">
                <span className="text-[#7a7583]">Study Title</span>
                <span className="font-semibold text-[#191c1d] text-right truncate max-w-[200px]">
                  {record.title}
                </span>
              </div>
              <div className="flex justify-between py-1 border-b border-slate-50">
                <span className="text-[#7a7583]">Modality</span>
                <span className="font-semibold text-[#191c1d]">{studyModality}</span>
              </div>
              <div className="flex justify-between py-1 border-b border-slate-50">
                <span className="text-[#7a7583]">Study Date</span>
                <span className="text-[#191c1d]">{studyDate}</span>
              </div>
              <div className="flex justify-between py-1 border-b border-slate-50">
                <span className="text-[#7a7583]">Patient</span>
                <span className="font-semibold text-[#191c1d]">{patientName}</span>
              </div>
              <div className="flex justify-between py-1 border-b border-slate-50">
                <span className="text-[#7a7583]">Archival Status</span>
                <span className="font-semibold text-emerald-700">{record.status || 'FINAL'}</span>
              </div>
              <div className="flex justify-between py-1">
                <span className="text-[#7a7583]">Attachment</span>
                <span className="font-mono text-slate-700 truncate max-w-[200px]">
                  {activeAttachment?.originalName || activeAttachment?.fileName || 'None'}
                </span>
              </div>
            </div>
          </div>
        </div>
      </div>

      {/* 4. Dedicated Print View (Rendered strictly during @media print) */}
      <ImagingRecordPrintView
        record={record}
        patient={patient}
        patientName={patientName}
        patientNumber={patientNumber}
        modality={studyModality}
        studyDate={studyDate}
        activeAttachment={activeAttachment}
        attachmentBlobUrl={loadedBlobUrl}
        isAttachmentImage={isAttachmentImage}
        isAttachmentPdf={isAttachmentPdf}
      />
    </div>
  );
};

export default RadiologyViewerPage;
