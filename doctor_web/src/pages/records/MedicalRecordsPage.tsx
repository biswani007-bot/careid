import React, { useState, useEffect, useMemo } from 'react';
import { useNavigate, useSearchParams, Link } from 'react-router-dom';
import {
  Activity,
  AlertCircle,
  ArrowRight,
  Check,
  CheckCircle2,
  ChevronDown,
  ChevronLeft,
  ChevronRight,
  Filter,
  Pill,
  Search,
  TrendingUp,
  Upload,
  RotateCw,
  X,
  User,
  Eye,
  FileText,
  Loader2,
  Building2,
  Stethoscope,
  Smile,
  Glasses,
  ExternalLink,
} from 'lucide-react';
import { cn } from '@/lib/utils';
import {
  usePatientList,
  usePatientProfile,
  usePatientRecords,
  usePatientVitals,
  usePatientAvatar,
} from '@/hooks/usePatients';
import {
  patientService,
  MedicalRecord,
  MedicalAttachment,
  extractLatestVitalsFromRecords,
  calculateAge,
} from '@/services/patientService';
import { prescriptionService, BackendPrescription } from '@/services/prescriptionService';
import { isIssuedPrescriptionStatus, prescriptionStatusLabel } from '@/utils/prescriptionLifecycle';
import { DocumentPreviewModal } from '@/components/shared/DocumentPreviewModal';
import { useClinicalSubject } from '@/context/ClinicalSubjectContext';
import { ClinicalPatientSelector } from '@/components/ClinicalPatientSelector';
import {
  appendSubjectQueryParams,
  buildSubjectSearchParams,
  filterRecordsByClinicalSubject,
  getSubjectCompositeKey,
  resolveProfileRoute,
  resolveSubjectFromSearchParams,
} from '@/utils/clinicalSubject';
import { formatGender } from '@/utils/enumFormatters';
import patientAvatarHero from '@/assets/avatars/patient-avatar-hero.png';
import patientAvatarMale from '@/assets/avatars/patient-avatar-male.png';

const RECORDS_PER_PAGE = 5;
const MEDICATIONS_PER_PAGE = 5;

type RecordCategory = 'all' | 'medical' | 'dental' | 'vision';

interface RecordClassification {
  isDental: boolean;
  isVision: boolean;
  isMedical: boolean;
  isLab: boolean;
  isRadiology: boolean;
  isClinical: boolean;
  isPrescription: boolean;
  primaryCategory: 'Dental Record' | 'Vision Record' | 'Medical Record' | 'Lab Report' | 'Radiology' | 'Prescription' | 'Clinical Note';
  primaryType: 'medical' | 'dental' | 'vision' | 'lab' | 'radiology' | 'consultations';
}

function classifyRecord(r: MedicalRecord): RecordClassification {
  const catUpper = (r.category || '').toUpperCase();
  const titleLower = (r.title || '').toLowerCase();
  const complaintLower = (r.chiefComplaint || '').toLowerCase();
  const notesLower = (r.clinicalNotes || '').toLowerCase();
  const allText = `${titleLower} ${complaintLower} ${notesLower}`;

  const encounterTypes = (r.encounters || []).map((e) => (e.encounterType || '').toUpperCase()).join(' ');

  // 1. Dental detection: explicit category DENTAL, encounter type, or dental keywords
  const isDental =
    catUpper === 'DENTAL' ||
    encounterTypes.includes('DENTAL') ||
    allText.includes('dental') ||
    allText.includes('tooth') ||
    allText.includes('teeth') ||
    allText.includes('endodontic') ||
    allText.includes('orthodontic') ||
    allText.includes('extraction') ||
    allText.includes('scaling') ||
    allText.includes('cavity') ||
    allText.includes('caries') ||
    allText.includes('root canal') ||
    allText.includes('gingiv');

  // 2. Vision detection: explicit category VISION, encounter type, or vision keywords
  const isVision =
    catUpper === 'VISION' ||
    encounterTypes.includes('VISION') ||
    encounterTypes.includes('OPHTHAL') ||
    allText.includes('vision') ||
    allText.includes('eye') ||
    allText.includes('refraction') ||
    allText.includes('optometry') ||
    allText.includes('ophthalm') ||
    allText.includes('glaucoma') ||
    allText.includes('cataract') ||
    allText.includes('spectacles') ||
    allText.includes('glasses') ||
    allText.includes('cornea') ||
    allText.includes('retina');

  // 3. Lab detection
  const hasLabAttachment = Boolean(
    r.attachments?.some(
      (a) =>
        a.category?.toLowerCase().includes('lab') ||
        (a.fileName?.toLowerCase().includes('lab') && a.mimeType?.toLowerCase().includes('pdf'))
    )
  );

  const isLab =
    !isDental &&
    !isVision &&
    (hasLabAttachment ||
      titleLower.includes('lab') ||
      titleLower.includes('panel') ||
      titleLower.includes('blood') ||
      titleLower.includes('metabolic') ||
      titleLower.includes('lipid') ||
      titleLower.includes('ecg'));

  // 4. Radiology detection
  const hasRadioAttachment = Boolean(
    r.attachments?.some(
      (a) =>
        a.category?.toLowerCase().includes('radio') ||
        a.category?.toLowerCase().includes('image') ||
        a.category?.toLowerCase().includes('dicom')
    )
  );

  const isRadiology =
    !isDental &&
    !isVision &&
    (hasRadioAttachment ||
      titleLower.includes('x-ray') ||
      titleLower.includes('mri') ||
      titleLower.includes('ct') ||
      titleLower.includes('scan') ||
      titleLower.includes('ultrasound') ||
      titleLower.includes('radiology') ||
      titleLower.includes('fluoroscopy'));

  // 5. Prescription detection
  const isPrescription = Boolean(
    (r.treatmentPlan &&
      (r.treatmentPlan.toLowerCase().includes('mg') ||
        r.treatmentPlan.toLowerCase().includes('daily') ||
        r.treatmentPlan.toLowerCase().includes('tablet') ||
        r.treatmentPlan.toLowerCase().includes('aspirin') ||
        r.treatmentPlan.toLowerCase().includes('medication') ||
        r.treatmentPlan.toLowerCase().includes('prescription') ||
        r.treatmentPlan.toLowerCase().includes('dose') ||
        r.treatmentPlan.toLowerCase().includes('therapy'))) ||
      titleLower.includes('prescription') ||
      titleLower.includes('medication') ||
      titleLower.includes('rx')
  );

  const isClinical = Boolean(
    r.clinicalNotes ||
      r.chiefComplaint ||
      r.followUpInstructions ||
      (r.diagnoses && r.diagnoses.length > 0) ||
      (r.encounters && r.encounters.length > 0) ||
      (r.vitalSigns && r.vitalSigns.length > 0) ||
      (r.procedures && r.procedures.length > 0) ||
      titleLower.includes('consultation') ||
      titleLower.includes('encounter') ||
      titleLower.includes('checkup') ||
      titleLower.includes('clinical') ||
      titleLower.includes('note') ||
      titleLower.includes('health') ||
      titleLower.includes('routine') ||
      titleLower.includes('admission') ||
      titleLower.includes('record') ||
      (!isLab && !isRadiology && !isDental && !isVision)
  );

  const isMedical = !isDental && !isVision && !isLab && !isRadiology;

  let primaryCategory: 'Dental Record' | 'Vision Record' | 'Medical Record' | 'Lab Report' | 'Radiology' | 'Prescription' | 'Clinical Note' = 'Medical Record';
  let primaryType: 'medical' | 'dental' | 'vision' | 'lab' | 'radiology' | 'consultations' = 'medical';

  if (isDental) {
    primaryCategory = 'Dental Record';
    primaryType = 'dental';
  } else if (isVision) {
    primaryCategory = 'Vision Record';
    primaryType = 'vision';
  } else if (isLab) {
    primaryCategory = 'Lab Report';
    primaryType = 'lab';
  } else if (isRadiology) {
    primaryCategory = 'Radiology';
    primaryType = 'radiology';
  } else if (isPrescription) {
    primaryCategory = 'Prescription';
    primaryType = 'consultations';
  } else {
    primaryCategory = 'Medical Record';
    primaryType = 'medical';
  }

  return {
    isDental,
    isVision,
    isMedical,
    isLab,
    isRadiology,
    isClinical,
    isPrescription,
    primaryCategory,
    primaryType,
  };
}

export const MedicalRecordsPage: React.FC = () => {
  const navigate = useNavigate();
  const [searchParams, setSearchParams] = useSearchParams();

  // Search and filter states
  const [searchQuery, setSearchQuery] = useState('');
  const [selectedType, setSelectedType] = useState<RecordCategory>('all');
  const [selectedFacility, setSelectedFacility] = useState('All Facilities');
  const [dateRange, setDateRange] = useState('All Time');
  const [recordTypeCheckboxes, setRecordTypeCheckboxes] = useState({
    medical: false,
    dental: false,
    vision: false,
  });

  // Dynamic facilities list from API
  const [facilities, setFacilities] = useState<string[]>(['All Facilities']);

  // Independent pagination states (5 items per page max)
  const [recordsPage, setRecordsPage] = useState(1);
  const [medicationsPage, setMedicationsPage] = useState(1);

  // 1. Resolve clinical subject from URL query params + ClinicalSubjectContext
  const { selectedSubject, setSelectedSubject, setAvailableSubjects } = useClinicalSubject();
  const resolvedSubject = resolveSubjectFromSearchParams(
    searchParams,
    undefined,
    selectedSubject
  );
  const activePatientId = resolvedSubject.bookingAccountId || resolvedSubject.patientProfileId || undefined;
  const activeFamilyMemberId = resolvedSubject.familyMemberId;
  const activeProfileLookupId = resolvedSubject.profileLookupId;
  const clinicalSubjectType = resolvedSubject.clinicalSubjectType;
  const hasActiveSubject = Boolean(activePatientId || activeFamilyMemberId);

  const subjectQueryPayload = useMemo(
    () => ({
      patientId: activePatientId,
      bookingAccountId: activePatientId,
      familyMemberId: activeFamilyMemberId,
      recipientType: clinicalSubjectType,
      clinicalSubjectType,
      clinicalSubjectId: resolvedSubject.clinicalSubjectId || activeFamilyMemberId || activePatientId,
      appointmentId: resolvedSubject.appointmentId,
      encounterId: resolvedSubject.encounterId,
    }),
    [
      activePatientId,
      activeFamilyMemberId,
      clinicalSubjectType,
      resolvedSubject.clinicalSubjectId,
      resolvedSubject.appointmentId,
      resolvedSubject.encounterId,
    ]
  );

  // Search state for patient directory selection when no patient is specified
  const [patientSearchTerm, setPatientSearchTerm] = useState('');
  const {
    patients: searchablePatients,
    isLoading: isSearchPatientsLoading,
    error: searchPatientsError,
  } = usePatientList({
    q: patientSearchTerm.trim() || undefined,
    limit: 25,
  });

  useEffect(() => {
    if (searchablePatients.length > 0) {
      setAvailableSubjects(
        searchablePatients.map((p) => ({
          subjectType: p.subjectType || (p.familyMemberId ? 'FAMILY_MEMBER' : 'PATIENT'),
          clinicalSubjectType:
            p.clinicalSubjectType || (p.familyMemberId ? 'FAMILY_MEMBER' : 'SELF'),
          clinicalSubjectId: p.clinicalSubjectId || p.familyMemberId || p.patientProfileId || p.id,
          patientProfileId: p.patientProfileId || p.id,
          bookingAccountId: p.bookingAccountId || p.patientProfileId || p.id,
          familyMemberId: p.familyMemberId || null,
          displayName: p.displayName || p.fullName,
          bookingUserName: p.bookingUserName,
          relationship: p.relationship || null,
          consentStatus: p.consentStatus || null,
        }))
      );
    }
  }, [searchablePatients, setAvailableSubjects]);

  // Load facilities from backend API
  useEffect(() => {
    async function loadFacilities() {
      try {
        const facList = await patientService.getFacilities();
        setFacilities(['All Facilities', ...facList]);
      } catch {
        setFacilities(['All Facilities']);
      }
    }
    loadFacilities();
  }, []);

  // 2. Fetch active patient/dependent profile & records from live backend
  const {
    patient,
    isLoading: isProfileLoading,
    error: profileError,
    refetch: refetchProfile,
  } = usePatientProfile(activeProfileLookupId);

  const {
    records,
    isLoading: isRecordsLoading,
    error: recordsError,
    refetch: refetchRecords,
  } = usePatientRecords(activePatientId || activeProfileLookupId, activeFamilyMemberId);

  const {
    latestVitals: vitalsFromEndpoint,
    isLoading: isVitalsLoading,
  } = usePatientVitals(activePatientId || activeProfileLookupId, activeFamilyMemberId);

  useEffect(() => {
    if (!patient) return;
    const guardianId =
      patient.bookingAccountId || patient.patientProfileId || activePatientId || patient.id;
    const fmId = activeFamilyMemberId || patient.familyMemberId || null;
    setSelectedSubject({
      subjectType: fmId ? 'FAMILY_MEMBER' : 'PATIENT',
      clinicalSubjectType: fmId ? 'FAMILY_MEMBER' : 'SELF',
      clinicalSubjectId: fmId || guardianId,
      patientProfileId: guardianId,
      bookingAccountId: guardianId,
      familyMemberId: fmId,
      displayName: patient.displayName || patient.fullName,
      bookingUserName: patient.bookingUserName,
      relationship: patient.relationship || null,
      consentStatus: patient.consentStatus || null,
      appointmentId: resolvedSubject.appointmentId,
      encounterId: resolvedSubject.encounterId,
    });
  }, [
    patient,
    activePatientId,
    activeFamilyMemberId,
    resolvedSubject.appointmentId,
    resolvedSubject.encounterId,
    setSelectedSubject,
  ]);

  const isLoading = isProfileLoading || isRecordsLoading || isVitalsLoading;

  // Attachment preview modal state
  const [previewRecord, setPreviewRecord] = useState<MedicalRecord | null>(null);
  const [previewAttachment, setPreviewAttachment] = useState<MedicalAttachment | null>(null);
  const [isPreviewModalOpen, setIsPreviewModalOpen] = useState(false);

  const handleOpenPreview = (rec: MedicalRecord, att: MedicalAttachment) => {
    setPreviewRecord(rec);
    setPreviewAttachment(att);
    setIsPreviewModalOpen(true);
  };

  const handleClosePreview = () => {
    setIsPreviewModalOpen(false);
    setPreviewRecord(null);
    setPreviewAttachment(null);
  };

  // Authorized backend prescriptions for Current Medications widget (never derived from SOAP treatmentPlan text)
  const [authorizedPrescriptions, setAuthorizedPrescriptions] = useState<BackendPrescription[]>([]);

  useEffect(() => {
    if (!hasActiveSubject || !activeProfileLookupId) {
      setAuthorizedPrescriptions([]);
      return;
    }
    let cancelled = false;
    prescriptionService
      .getPatientPrescriptions(
        activeProfileLookupId,
        activeFamilyMemberId,
        activeFamilyMemberId ? 'FAMILY_MEMBER' : 'SELF'
      )
      .then((res) => {
        if (!cancelled) {
          setAuthorizedPrescriptions(Array.isArray(res) ? res : []);
        }
      })
      .catch(() => {
        if (!cancelled) setAuthorizedPrescriptions([]);
      });
    return () => {
      cancelled = true;
    };
  }, [hasActiveSubject, activeProfileLookupId, activeFamilyMemberId]);

  // Strict clinical-subject isolation (SELF vs FAMILY_MEMBER)
  const patientRecords = useMemo(() => {
    if (!hasActiveSubject) return [];
    return filterRecordsByClinicalSubject(records, {
      activePatientId: activePatientId || activeProfileLookupId,
      activeFamilyMemberId,
      patientId: patient?.id,
      patientUserId: patient?.userId,
      scopedToDedicatedFamilyEndpoint: Boolean(activeFamilyMemberId),
    });
  }, [
    records,
    hasActiveSubject,
    activePatientId,
    activeProfileLookupId,
    activeFamilyMemberId,
    patient?.id,
    patient?.userId,
  ]);

  // Determine primary associated facility name without hardcoding placeholders
  const defaultFacilityName = patient?.currentCity || 'Authorized Facility';

  // Check if any filter is active
  const hasActiveFilters = useMemo(() => {
    return (
      Boolean(searchQuery.trim()) ||
      selectedType !== 'all' ||
      selectedFacility !== 'All Facilities' ||
      dateRange !== 'All Time' ||
      recordTypeCheckboxes.medical ||
      recordTypeCheckboxes.dental ||
      recordTypeCheckboxes.vision
    );
  }, [searchQuery, selectedType, selectedFacility, dateRange, recordTypeCheckboxes]);

  const handleClearFilters = () => {
    setSearchQuery('');
    setSelectedType('all');
    setSelectedFacility('All Facilities');
    setDateRange('All Time');
    setRecordTypeCheckboxes({
      medical: false,
      dental: false,
      vision: false,
    });
    setRecordsPage(1);
  };

  // Reset pagination when search / filter criteria change
  useEffect(() => {
    setRecordsPage(1);
  }, [searchQuery, selectedType, selectedFacility, dateRange, recordTypeCheckboxes]);

  // Reset pagination when active patient/subject changes
  useEffect(() => {
    setRecordsPage(1);
    setMedicationsPage(1);
  }, [activePatientId, activeFamilyMemberId]);

  // Comprehensive multi-criteria filtering on authentic patient records
  const filteredRecords = useMemo(() => {
    return patientRecords.filter((r) => {
      const cats = classifyRecord(r);

      // A. Category Tab Filter (All, Medical, Dental, Vision)
      // Exclude Labs and Radiology records from Health Records categories
      if (!cats.isMedical && !cats.isDental && !cats.isVision) return false;
      if (selectedType === 'medical' && !cats.isMedical) return false;
      if (selectedType === 'dental' && !cats.isDental) return false;
      if (selectedType === 'vision' && !cats.isVision) return false;

      // B. Record Type Checkboxes
      const anyCheckboxActive =
        recordTypeCheckboxes.medical ||
        recordTypeCheckboxes.dental ||
        recordTypeCheckboxes.vision;

      if (anyCheckboxActive) {
        const matchesSelectedCheckboxes =
          (recordTypeCheckboxes.medical && cats.isMedical) ||
          (recordTypeCheckboxes.dental && cats.isDental) ||
          (recordTypeCheckboxes.vision && cats.isVision);

        if (!matchesSelectedCheckboxes) return false;
      }

      // C. Search Record Text
      if (searchQuery.trim()) {
        const q = searchQuery.trim().toLowerCase();
        const titleMatch = (r.title || '').toLowerCase().includes(q);
        const categoryMatch = cats.primaryCategory.toLowerCase().includes(q);
        const complaintMatch = (r.chiefComplaint || '').toLowerCase().includes(q);
        const notesMatch = (r.clinicalNotes || '').toLowerCase().includes(q);
        const planMatch = (r.treatmentPlan || '').toLowerCase().includes(q);
        const followUpMatch = (r.followUpInstructions || '').toLowerCase().includes(q);
        const diagnosesMatch = Boolean(
          r.diagnoses?.some(
            (d) =>
              (d.description || '').toLowerCase().includes(q) ||
              (d.code || '').toLowerCase().includes(q)
          )
        );
        const attachmentsMatch = Boolean(
          r.attachments?.some(
            (a) =>
              (a.fileName || '').toLowerCase().includes(q) ||
              (a.originalName || '').toLowerCase().includes(q) ||
              (a.category || '').toLowerCase().includes(q)
          )
        );

        const anySearchMatch =
          titleMatch ||
          categoryMatch ||
          complaintMatch ||
          notesMatch ||
          planMatch ||
          followUpMatch ||
          diagnosesMatch ||
          attachmentsMatch;

        if (!anySearchMatch) return false;
      }

      // D. Date Range Filter
      if (dateRange && dateRange !== 'All Time' && dateRange !== 'All History') {
        const recDate = new Date(r.createdAt || Date.now());
        const now = new Date();
        let days = 180;
        if (dateRange === 'Past 1 Month' || dateRange === 'Past 30 Days') days = 30;
        else if (dateRange === 'Past 3 Months') days = 90;
        else if (dateRange === 'Past 6 Months') days = 180;
        else if (dateRange === 'Past Year' || dateRange === 'Past 1 Year') days = 365;

        const cutoff = new Date(now.getTime() - days * 24 * 60 * 60 * 1000);
        if (recDate < cutoff) return false;
      }

      // E. Hospital / Clinic Facility Filter
      if (selectedFacility && selectedFacility !== 'All Facilities') {
        const assignedFacility = (r.facilityName || r.facility || defaultFacilityName).toLowerCase();
        if (!assignedFacility.includes(selectedFacility.toLowerCase())) return false;
      }

      return true;
    });
  }, [
    patientRecords,
    selectedType,
    recordTypeCheckboxes,
    searchQuery,
    dateRange,
    selectedFacility,
    defaultFacilityName,
  ]);

  // Format filtered records for view display using authentic backend fields,
  // collapsing redundant presentations of the exact same underlying scanned document
  // while keeping all underlying records intact.
  const mappedRecords = useMemo(() => {
    const deduped: typeof filteredRecords = [];
    const seenDocKeys = new Map<string, number>();

    const getUnderlyingDocKey = (r: (typeof filteredRecords)[number]): string | null => {
      const att = r.attachments?.[0] as (NonNullable<typeof r.attachments>[number] & { checksum?: string }) | undefined;
      if (!att) return null;
      const titleKey = (r.title || '').trim().toLowerCase();
      const dateKey = r.createdAt ? String(r.createdAt).slice(0, 10) : '';
      const checksum = att.checksum ? String(att.checksum).trim().toLowerCase() : '';
      const origName = (att.originalName || '').trim().toLowerCase();
      const fileSize = att.fileSize ? String(att.fileSize) : '';
      if (checksum) {
        return `${r.patientProfileId || ''}|${titleKey}|sha:${checksum}`;
      }
      if (origName && fileSize && dateKey) {
        return `${r.patientProfileId || ''}|${titleKey}|${dateKey}|${origName}|${fileSize}`;
      }
      return null;
    };

    for (const r of filteredRecords) {
      const key = getUnderlyingDocKey(r);
      if (!key) {
        deduped.push(r);
        continue;
      }
      if (!seenDocKeys.has(key)) {
        seenDocKeys.set(key, deduped.length);
        deduped.push(r);
      } else {
        // Prefer the record that carries richer structured/JSON notes or LAB_RESULT classification
        const existingIdx = seenDocKeys.get(key)!;
        const existing = deduped[existingIdx];
        const rIsRicher =
          (r.clinicalNotes || '').trim().startsWith('{') &&
          !(existing.clinicalNotes || '').trim().startsWith('{');
        if (rIsRicher) {
          deduped[existingIdx] = r;
        }
      }
    }

    return deduped.map((r) => {
      const cats = classifyRecord(r);
      const isNormal = r.status === 'FINAL' || r.status === 'COMPLETED' || r.status === 'ACTIVE';
      const displayStatus =
        r.status === 'FINAL'
          ? 'Final'
          : r.status === 'COMPLETED'
          ? 'Completed'
          : r.status === 'ACTIVE'
          ? 'Active'
          : r.status === 'DRAFT'
          ? 'Draft'
          : r.status === 'AMENDED'
          ? 'Amended'
          : r.status === 'ARCHIVED'
          ? 'Archived'
          : r.status || 'Active';

      const isVerified = Boolean(
        r.isVerified === true ||
        r.verificationStatus === 'VERIFIED' ||
        r.status === 'VERIFIED'
      );

      const encounterFacility = r.encounters?.[0]?.facilityName;
      const facilityDisplay = r.facilityName || r.facility || encounterFacility || defaultFacilityName;
      const encounterPhysician = r.encounters?.[0]?.providerName;
      const physicianDisplay = r.doctorName || r.providerName || encounterPhysician;
      const locationString = physicianDisplay ? `${facilityDisplay} • ${physicianDisplay}` : facilityDisplay;

      let accentColor = 'border-l-[#5b14b8]';
      let categoryBadgeStyle = 'bg-purple-50 text-[#5b14b8] border-purple-200';

      if (cats.isDental) {
        accentColor = 'border-l-[#0284c7]';
        categoryBadgeStyle = 'bg-sky-50 text-sky-800 border-sky-200';
      } else if (cats.isVision) {
        accentColor = 'border-l-[#0d9488]';
        categoryBadgeStyle = 'bg-teal-50 text-teal-800 border-teal-200';
      } else if (cats.isLab) {
        accentColor = 'border-l-[#d97706]';
        categoryBadgeStyle = 'bg-amber-50 text-amber-800 border-amber-200';
      } else if (cats.isRadiology) {
        accentColor = 'border-l-[#4f46e5]';
        categoryBadgeStyle = 'bg-indigo-50 text-indigo-800 border-indigo-200';
      }

      return {
        id: r.id,
        rawRecord: r,
        title: r.title || 'Clinical Encounter Note',
        category: cats.primaryCategory,
        categoryBadgeStyle,
        type: cats.primaryType,
        date: r.createdAt
          ? new Date(r.createdAt).toLocaleDateString('en-US', {
              month: 'short',
              day: 'numeric',
              year: 'numeric',
            })
          : 'Date unavailable',
        facility: locationString,
        status: displayStatus,
        statusType: isNormal ? 'normal' : 'review',
        badge: isVerified ? 'Verified' : 'Unverified',
        badgeType: isVerified ? 'verified' : 'unverified',
        accentColor,
        actionUrl: appendSubjectQueryParams(`/records/${encodeURIComponent(r.id)}`, subjectQueryPayload),
        attachments: r.attachments || [],
      };
    });
  }, [filteredRecords, defaultFacilityName, subjectQueryPayload]);

  // Latest Vitals genuinely extracted from dedicated vitals endpoint, authentic patient records, or profile
  const latestVitals = useMemo(() => {
    if (!hasActiveSubject) return null;
    if (vitalsFromEndpoint && (vitalsFromEndpoint.bp || vitalsFromEndpoint.hr || vitalsFromEndpoint.spo2 || vitalsFromEndpoint.temp)) {
      return vitalsFromEndpoint;
    }
    const fromRecords = extractLatestVitalsFromRecords(patientRecords);
    if (fromRecords && (fromRecords.bp || fromRecords.hr || fromRecords.spo2 || fromRecords.temp)) {
      return fromRecords;
    }
    if (patient?.vitals && (patient.vitals.bp || patient.vitals.hr || patient.vitals.spo2 || patient.vitals.temp)) {
      return patient.vitals;
    }
    return fromRecords || vitalsFromEndpoint;
  }, [vitalsFromEndpoint, patientRecords, patient?.vitals, hasActiveSubject]);

  // Current Medications strictly sourced from authorized electronic prescriptions (never SOAP treatmentPlan text)
  const currentMedications = useMemo(() => {
    if (!hasActiveSubject || authorizedPrescriptions.length === 0) return [];
    const meds: Array<{
      id: string;
      medicine: string;
      dose: string;
      frequency: string;
      duration: string;
      status: string;
      statusType: 'active' | 'completed';
    }> = [];

    for (const rx of authorizedPrescriptions) {
      if (activeFamilyMemberId) {
        if (rx.familyMemberId !== activeFamilyMemberId) continue;
      } else if (rx.familyMemberId) {
        continue;
      }
      const isAct = isIssuedPrescriptionStatus(rx.status);
      const displayStatus = isAct ? 'Active' : prescriptionStatusLabel(rx.status);
      const items =
        rx.medications && rx.medications.length > 0
          ? rx.medications
          : rx.items && rx.items.length > 0
          ? rx.items
          : [];
      if (items.length > 0) {
        items.forEach((m, idx) => {
          const medName =
            ('drugName' in m ? m.drugName : undefined) ||
            ('name' in m ? m.name : undefined) ||
            rx.title ||
            'Medication';
          const durationStr =
            'durationDays' in m && m.durationDays
              ? `${m.durationDays} days`
              : 'duration' in m && m.duration
              ? String(m.duration)
              : '—';
          meds.push({
            id: `${rx.id}-${idx}`,
            medicine: medName,
            dose: m.dosage || '—',
            frequency: m.frequency || 'As directed',
            duration: durationStr,
            status: displayStatus,
            statusType: isAct ? 'active' : 'completed',
          });
        });
      } else if (rx.title) {
        meds.push({
          id: rx.id,
          medicine: rx.title,
          dose: '—',
          frequency: 'As directed',
          duration: '—',
          status: displayStatus,
          statusType: isAct ? 'active' : 'completed',
        });
      }
    }
    return meds;
  }, [hasActiveSubject, authorizedPrescriptions, activeFamilyMemberId]);

  // Derived pagination for Medical Records (5 items max per page)
  const totalRecordPages = Math.max(1, Math.ceil(mappedRecords.length / RECORDS_PER_PAGE));
  const safeRecordsPage = Math.min(Math.max(1, recordsPage), totalRecordPages);
  const paginatedRecords = useMemo(() => {
    const startIdx = (safeRecordsPage - 1) * RECORDS_PER_PAGE;
    return mappedRecords.slice(startIdx, startIdx + RECORDS_PER_PAGE);
  }, [mappedRecords, safeRecordsPage]);

  // Derived pagination for Current Medications (5 items max per page)
  const totalMedicationPages = Math.max(1, Math.ceil(currentMedications.length / MEDICATIONS_PER_PAGE));
  const safeMedicationsPage = Math.min(Math.max(1, medicationsPage), totalMedicationPages);
  const paginatedMedications = useMemo(() => {
    const startIdx = (safeMedicationsPage - 1) * MEDICATIONS_PER_PAGE;
    return currentMedications.slice(startIdx, startIdx + MEDICATIONS_PER_PAGE);
  }, [currentMedications, safeMedicationsPage]);

  const isPatientVerified = Boolean(
    patient?.profileStatus === 'VERIFIED' ||
    patient?.userStatus === 'VERIFIED' ||
    (patient as Record<string, unknown> | null)?.isVerified === true
  );

  const healthVaultId =
    patient?.healthCard?.cardNumber ||
    (patient?.patientNumber && !patient.patientNumber.startsWith('PT-CAREID-2026') ? patient.patientNumber : null);

  // Determine avatar with authenticated streaming resolver & gender fallback
  const avatarSrc = usePatientAvatar(patient?.photoUrl, patient?.gender);

  return (
    <div className="w-full space-y-6" data-node-id="1:6023">
      {/* Document Preview Modal */}
      <DocumentPreviewModal
        isOpen={isPreviewModalOpen}
        onClose={handleClosePreview}
        record={previewRecord}
        attachment={previewAttachment}
        patientName={patient?.fullName}
        patientNumber={patient?.patientNumber}
      />

      <ClinicalPatientSelector
        onChangePatient={() => {
          setSelectedSubject(null);
          setSearchParams({});
        }}
        onSelect={(subj) => {
          setSearchParams(
            buildSubjectSearchParams({
              patientId: subj.bookingAccountId || subj.patientProfileId,
              bookingAccountId: subj.bookingAccountId || subj.patientProfileId,
              familyMemberId: subj.familyMemberId,
              recipientType: subj.clinicalSubjectType,
              clinicalSubjectType: subj.clinicalSubjectType,
              clinicalSubjectId: subj.clinicalSubjectId,
              appointmentId: subj.appointmentId,
              encounterId: subj.encounterId,
            })
          );
        }}
      />

      {/* Profile Error Banner (if any) */}
      {profileError && hasActiveSubject && (
        <div className="p-4 rounded-xl border border-rose-200 bg-rose-50 text-rose-800 text-xs flex items-center justify-between gap-3">
          <div className="flex items-center gap-2">
            <AlertCircle className="size-4 text-rose-600 shrink-0" />
            <span>Patient identification error: {profileError}</span>
          </div>
          <button
            type="button"
            onClick={() => setSearchParams({})}
            className="px-3 py-1 bg-white border border-rose-300 text-rose-700 font-semibold rounded-lg hover:bg-rose-100 transition-colors cursor-pointer"
          >
            Select from Directory
          </button>
        </div>
      )}

      {/* CONDITIONAL RENDERING: Patient Selection vs 3-Column Workspace */}
      {!hasActiveSubject ? (
        /* 1. Patient Selection Required View (Matches Prescriptions Page) */
        <div className="bg-white border border-[#cbc4d4] rounded-2xl p-6 shadow-sm space-y-6">
          <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-4 pb-4 border-b border-[#e1e3e4]">
            <div className="space-y-1">
              <h2 className="text-xl font-bold text-[#191c1d] flex items-center gap-2">
                <User className="size-5 text-[#28006d]" />
                <span>Select Patient to View Health Records</span>
              </h2>
              <p className="text-xs text-[#494552]">
                CareID requires an explicit clinical patient context. Select a patient from your clinical registry to view medical, dental, and vision records.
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

          {/* Patient Selection Table / Cards */}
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
              {searchablePatients.map((p) => {
                const isFamily =
                  p.subjectType === 'FAMILY_MEMBER' ||
                  p.clinicalSubjectType === 'FAMILY_MEMBER' ||
                  Boolean(p.familyMemberId);
                const guardianId = p.bookingAccountId || p.patientProfileId || p.id;
                const fmId = isFamily ? p.familyMemberId || null : null;
                return (
                  <div
                    key={getSubjectCompositeKey(p)}
                    className="p-4 flex flex-col sm:flex-row sm:items-center justify-between gap-4 hover:bg-slate-50 transition-colors"
                  >
                    <div className="flex items-center gap-3.5">
                      <div className="size-10 rounded-full bg-[#3f1d8b]/10 text-[#28006d] font-bold text-sm flex items-center justify-center shrink-0">
                        {p.fullName ? p.fullName.slice(0, 2).toUpperCase() : 'PT'}
                      </div>
                      <div>
                        <div className="flex items-center gap-2 flex-wrap">
                          <span className="font-semibold text-sm text-[#191c1d]">
                            {p.displayName || p.fullName}
                          </span>
                          <span className="bg-[#3f1d8b]/15 text-[#28006d] text-xs font-semibold px-2 py-0.5 rounded">
                            #{p.patientNumber}
                          </span>
                          {isFamily && (
                            <span className="bg-indigo-50 text-indigo-700 border border-indigo-200 text-[11px] font-semibold px-2 py-0.5 rounded-full">
                              Family Member{p.relationship ? ` (${p.relationship})` : ''}
                            </span>
                          )}
                        </div>
                        <div className="text-xs text-[#494552] flex flex-wrap items-center gap-x-3 gap-y-0.5 mt-0.5">
                          {isFamily && p.bookingUserName && (
                            <>
                              <span>Booked by: {p.bookingUserName}</span>
                              <span>•</span>
                            </>
                          )}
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
                        to={resolveProfileRoute(guardianId, fmId)}
                        className="px-3 py-1.5 rounded-lg border border-[#cbc4d4] text-xs font-semibold text-[#191c1d] hover:bg-slate-100 transition-colors"
                      >
                        View Profile
                      </Link>
                      <button
                        type="button"
                        onClick={() => {
                          setSelectedSubject({
                            subjectType: isFamily ? 'FAMILY_MEMBER' : 'PATIENT',
                            clinicalSubjectType: isFamily ? 'FAMILY_MEMBER' : 'SELF',
                            clinicalSubjectId: fmId || guardianId,
                            patientProfileId: guardianId,
                            bookingAccountId: guardianId,
                            familyMemberId: fmId,
                            displayName: p.displayName || p.fullName,
                            bookingUserName: p.bookingUserName,
                            relationship: p.relationship || null,
                            consentStatus: p.consentStatus || null,
                          });
                          setSearchParams(
                            buildSubjectSearchParams({
                              patientId: guardianId,
                              bookingAccountId: guardianId,
                              familyMemberId: fmId,
                              recipientType: isFamily ? 'FAMILY_MEMBER' : 'SELF',
                              clinicalSubjectType: isFamily ? 'FAMILY_MEMBER' : 'SELF',
                              clinicalSubjectId: fmId || guardianId,
                            })
                          );
                        }}
                        className="px-3.5 py-1.5 rounded-lg bg-[#28006d] hover:bg-[#3f1d8b] text-white text-xs font-semibold transition-colors flex items-center gap-1.5 shadow-xs cursor-pointer"
                      >
                        <span>Select Subject</span>
                        <ArrowRight className="size-3.5" />
                      </button>
                    </div>
                  </div>
                );
              })}
            </div>
          )}
        </div>
      ) : (
        /* 2. Active Patient Medical Records Workspace */
        <>
          {/* Patient Summary Header Bar */}
          <section
            aria-label="Patient Summary"
            className="bg-white border border-[#cbc4d4] rounded-2xl p-5 shadow-sm flex flex-col xl:flex-row xl:items-center justify-between gap-4 flex-wrap"
          >
            <div className="flex items-center gap-4 min-w-0">
              <div className="size-14 rounded-full overflow-hidden shrink-0 border border-slate-200 shadow-sm bg-slate-100">
                <img
                  src={avatarSrc}
                  alt={patient?.fullName || 'Patient'}
                  className="size-full object-cover"
                  onError={(e) => {
                    const target = e.currentTarget;
                    const fallback =
                      patient?.gender?.toLowerCase() === 'female'
                        ? patientAvatarHero
                        : patientAvatarMale;
                    if (target.src !== fallback) {
                      target.src = fallback;
                    }
                  }}
                />
              </div>
              <div className="space-y-1 min-w-0 flex-1">
                <div className="flex items-center gap-2.5 flex-wrap">
                  <h1 className="text-2xl font-bold text-[#191c1d] leading-7 max-w-full [overflow-wrap:anywhere]">
                    {patient?.fullName || 'Patient Medical Records'}
                  </h1>
                  <span
                    className={`inline-flex items-center px-2.5 py-0.5 rounded-full text-xs font-semibold border ${
                      activeFamilyMemberId
                        ? 'bg-indigo-50 text-indigo-800 border-indigo-200'
                        : 'bg-slate-100 text-slate-700 border-slate-200'
                    }`}
                  >
                    {activeFamilyMemberId
                      ? `Family Member${patient?.relationship ? ` (${patient.relationship})` : ''}`
                      : 'Self'}
                  </span>
                  {activeFamilyMemberId && patient?.bookingUserName && (
                    <span className="text-xs text-[#494552] bg-slate-100 px-2.5 py-0.5 rounded-full">
                      Booked by: {patient.bookingUserName}
                    </span>
                  )}
                  {isPatientVerified ? (
                    <span className="inline-flex items-center gap-1 px-2.5 py-0.5 rounded-full text-xs font-semibold bg-[#e0f7fa] text-[#00838f]">
                      <Check className="size-3 stroke-[3]" aria-hidden="true" />
                      <span>Verified</span>
                    </span>
                  ) : (
                    <span className="inline-flex items-center gap-1 px-2.5 py-0.5 rounded-full text-xs font-semibold bg-slate-100 text-[#494552] border border-slate-200">
                      <span>Unverified Profile</span>
                    </span>
                  )}
                </div>
                <div className="flex items-center gap-2 text-xs font-medium text-[#494552] flex-wrap">
                  {patient?.patientNumber && patient.patientNumber !== patient.phone && (
                    <>
                      <span className="text-[#28006d] font-bold">
                        #{patient.patientNumber}
                      </span>
                      <span>•</span>
                    </>
                  )}
                  {healthVaultId && (
                    <>
                      <span className="text-[#00838f] font-semibold">
                        HV-ID: {healthVaultId}
                      </span>
                      <span>•</span>
                    </>
                  )}
                  <span>{formatGender(patient?.gender, 'Gender unrecorded')}</span>
                  <span>•</span>
                  <span className="inline-flex items-center text-emerald-700 font-semibold">
                    <span className="size-1.5 rounded-full bg-emerald-500 mr-1.5" aria-hidden="true" />
                    {patient?.profileStatus || patient?.userStatus || 'Active'}
                  </span>
                </div>
              </div>
            </div>

            {/* Action Controls on Summary Bar */}
            <div className="flex items-center gap-3 flex-wrap">
              <button
                type="button"
                onClick={() => {
                  refetchProfile();
                  refetchRecords();
                }}
                disabled={isLoading}
                className="h-10 px-4 rounded-lg bg-white border border-[#cbc4d4] text-xs font-semibold text-[#191c1d] hover:bg-slate-50 transition-colors shadow-sm focus:outline-none focus:ring-2 focus:ring-[#5b14b8] flex items-center gap-1.5 cursor-pointer disabled:opacity-50"
                title="Reload records and patient telemetry"
              >
                <RotateCw className={cn("size-3.5 text-[#5b14b8]", isLoading && "animate-spin")} />
                <span>Refresh</span>
              </button>

              <button
                type="button"
                onClick={() =>
                  navigate(resolveProfileRoute(activePatientId, activeFamilyMemberId))
                }
                className="h-10 px-4 rounded-lg bg-white border border-[#cbc4d4] text-xs font-semibold text-[#191c1d] hover:bg-slate-50 transition-colors shadow-sm focus:outline-none focus:ring-2 focus:ring-[#5b14b8] flex items-center gap-1.5 cursor-pointer"
              >
                <span>Profile</span>
                <ExternalLink className="size-3 text-[#5b14b8]" />
              </button>

              <button
                type="button"
                onClick={() =>
                  navigate(appendSubjectQueryParams('/records/upload', subjectQueryPayload))
                }
                className="h-10 px-4 rounded-lg bg-white border border-[#cbc4d4] text-xs font-semibold text-[#191c1d] hover:bg-slate-50 transition-colors shadow-sm focus:outline-none focus:ring-2 focus:ring-[#5b14b8] flex items-center gap-1.5 cursor-pointer"
              >
                <Upload className="size-3.5 text-[#5b14b8]" />
                <span>Upload Record</span>
              </button>

              {/* Canonical Primary Action Button */}
              <button
                type="button"
                onClick={() => {
                  const recAge = patient?.dateOfBirth ? calculateAge(patient.dateOfBirth) : null;
                  navigate(
                    appendSubjectQueryParams(
                      '/treatment-offers/new/step-1',
                      subjectQueryPayload
                    ),
                    {
                      state: {
                        patientId: activePatientId,
                        bookingAccountId: activePatientId,
                        familyMemberId: activeFamilyMemberId,
                        recipientType: clinicalSubjectType,
                        clinicalSubjectType,
                        clinicalSubjectId:
                          resolvedSubject.clinicalSubjectId ||
                          activeFamilyMemberId ||
                          activePatientId,
                        relationship: patient?.relationship || undefined,
                        bookingUserName: patient?.bookingUserName || undefined,
                        patientName: patient?.fullName,
                        patientCid: patient?.patientNumber,
                        patientGender: patient?.gender,
                        patientAge: recAge !== null ? `${recAge}` : undefined,
                        patientBlood: patient?.bloodGroup || undefined,
                        patientDob: patient?.dateOfBirth || undefined,
                        patientAllergy: patient?.knownAllergies?.join(', '),
                        insuranceStatus: patient?.insurancePolicy?.providerName
                          ? `Insured (${patient.insurancePolicy.providerName})`
                          : undefined,
                      },
                    }
                  );
                }}
                className="h-10 px-5 rounded-lg bg-gradient-to-b from-[#a44cff] to-[#5b14b8] text-white text-xs font-semibold hover:opacity-95 transition-all shadow-sm focus:outline-none focus:ring-2 focus:ring-[#5b14b8] cursor-pointer"
              >
                <span>Start Consultation</span>
              </button>
            </div>
          </section>

          {/* 3-Column Workspace Grid */}
          <div className="grid grid-cols-1 lg:grid-cols-12 gap-6 items-start">
            {/* Left Column: Filter Records (Span 3) */}
            <aside className="lg:col-span-3 space-y-4" aria-label="Record Filters">
              <div className="bg-white border border-[#cbc4d4] rounded-2xl p-5 shadow-sm space-y-5">
                <div className="flex items-center justify-between pb-1 border-b border-slate-100">
                  <div className="flex items-center gap-2 text-base font-bold text-[#191c1d]">
                    <Filter className="size-4 text-[#191c1d]" aria-hidden="true" />
                    <h2>Filter Records</h2>
                  </div>
                  {hasActiveFilters && (
                    <button
                      type="button"
                      onClick={handleClearFilters}
                      className="text-xs font-semibold text-[#5b14b8] hover:underline flex items-center gap-1 cursor-pointer"
                      title="Reset all filters to defaults"
                    >
                      <X className="size-3" />
                      <span>Clear All</span>
                    </button>
                  )}
                </div>

                {/* Search in Patient Records */}
                <div className="space-y-1.5">
                  <label className="text-xs font-bold text-[#191c1d]">Search Records</label>
                  <div className="relative">
                    <Search className="size-4 absolute left-3 top-3 text-[#7a7583]" aria-hidden="true" />
                    <input
                      type="text"
                      placeholder="Title, doctor, note, file..."
                      value={searchQuery}
                      onChange={(e) => setSearchQuery(e.target.value)}
                      className="w-full h-10 pl-9 pr-3 bg-[#f8f9fa] border border-[#cbc4d4] rounded-lg text-sm text-[#191c1d] placeholder:text-[#7a7583] focus:outline-none focus:ring-2 focus:ring-[#5b14b8]"
                    />
                  </div>
                </div>

                {/* Filter: Clinical Categories */}
                <div className="space-y-2">
                  <label className="text-xs font-bold text-[#191c1d]">Record Category</label>
                  <div className="space-y-2">
                    {[
                      { id: 'medical', label: 'Medical Records', icon: Stethoscope },
                      { id: 'dental', label: 'Dental Records', icon: Smile },
                      { id: 'vision', label: 'Vision Records', icon: Glasses },
                    ].map((item) => {
                      const Icon = item.icon;
                      return (
                        <label
                          key={item.id}
                          className="flex items-center gap-2.5 text-xs text-[#191c1d] hover:text-[#5b14b8] cursor-pointer"
                        >
                          <input
                            type="checkbox"
                            checked={recordTypeCheckboxes[item.id as keyof typeof recordTypeCheckboxes]}
                            onChange={(e) => {
                              setRecordTypeCheckboxes((prev) => ({
                                ...prev,
                                [item.id]: e.target.checked,
                              }));
                            }}
                            className="size-4 rounded border-slate-300 text-[#5b14b8] focus:ring-[#5b14b8] cursor-pointer"
                          />
                          <Icon className="size-3.5 text-slate-500" />
                          <span>{item.label}</span>
                        </label>
                      );
                    })}
                  </div>
                </div>

                {/* Filter: Date Range */}
                <div className="space-y-2">
                  <label className="text-xs font-bold text-[#191c1d]">Date Range</label>
                  <div className="relative">
                    <select
                      value={dateRange}
                      onChange={(e) => setDateRange(e.target.value)}
                      className="w-full h-10 px-3 bg-[#f8f9fa] border border-[#cbc4d4] rounded-lg text-xs text-[#191c1d] appearance-none focus:outline-none focus:ring-2 focus:ring-[#5b14b8] cursor-pointer"
                    >
                      <option value="Past 6 Months">Past 6 Months</option>
                      <option value="Past 3 Months">Past 3 Months</option>
                      <option value="Past 1 Month">Past 1 Month</option>
                      <option value="Past Year">Past Year</option>
                      <option value="All Time">All Time</option>
                    </select>
                    <ChevronDown className="size-4 absolute right-3 top-3 text-[#494552] pointer-events-none" aria-hidden="true" />
                  </div>
                </div>

                {/* Filter: Hospital / Clinic */}
                <div className="space-y-2">
                  <label className="text-xs font-bold text-[#191c1d]">Hospital / Clinic</label>
                  <div className="relative">
                    <select
                      value={selectedFacility}
                      onChange={(e) => setSelectedFacility(e.target.value)}
                      className="w-full h-10 px-3 bg-[#f8f9fa] border border-[#cbc4d4] rounded-lg text-xs text-[#191c1d] appearance-none focus:outline-none focus:ring-2 focus:ring-[#5b14b8] cursor-pointer"
                    >
                      {facilities.map((fac) => (
                        <option key={fac} value={fac}>
                          {fac}
                        </option>
                      ))}
                    </select>
                    <ChevronDown className="size-4 absolute right-3 top-3 text-[#494552] pointer-events-none" aria-hidden="true" />
                  </div>
                </div>
              </div>
            </aside>

            {/* Middle Column: Records Timeline (Span 6) */}
            <div className="lg:col-span-6 space-y-4" role="region" aria-label="Chronological Records Timeline">
              {/* Category Pills Row */}
              <div className="flex items-center justify-between gap-2 overflow-x-auto pb-1">
                <div className="flex items-center gap-1.5 flex-wrap">
                  {[
                    { id: 'all', label: 'All Records' },
                    { id: 'medical', label: 'Medical' },
                    { id: 'dental', label: 'Dental' },
                    { id: 'vision', label: 'Vision' },
                  ].map((chip) => (
                    <button
                      key={chip.id}
                      type="button"
                      onClick={() => setSelectedType(chip.id as RecordCategory)}
                      className={cn(
                        'h-8 px-3.5 rounded-full text-xs font-semibold whitespace-nowrap transition-colors focus:outline-none cursor-pointer',
                        selectedType === chip.id
                          ? 'bg-[#28006d] text-white shadow-xs'
                          : 'bg-white border border-[#cbc4d4] text-[#494552] hover:bg-slate-50'
                      )}
                    >
                      {chip.label}
                    </button>
                  ))}
                </div>

                <div className="text-xs font-medium text-[#7a7583] whitespace-nowrap">
                  {mappedRecords.length > 0 ? (
                    <>
                      Showing{' '}
                      <span className="font-bold text-[#191c1d]">
                        {(safeRecordsPage - 1) * RECORDS_PER_PAGE + 1}–
                        {Math.min(safeRecordsPage * RECORDS_PER_PAGE, mappedRecords.length)}
                      </span>{' '}
                      of <span className="font-bold text-[#191c1d]">{mappedRecords.length}</span>
                    </>
                  ) : (
                    <>Showing <span className="font-bold text-[#191c1d]">0</span> records</>
                  )}
                </div>
              </div>

              {/* Chronological List of Cards */}
              <div className="space-y-3.5">
                {paginatedRecords.length > 0 ? (
                  paginatedRecords.map((record) => (
                    <article
                      key={record.id}
                      className={cn(
                        "bg-white border border-[#cbc4d4] rounded-2xl p-5 shadow-sm hover:shadow-md transition-all space-y-3.5 border-l-4",
                        record.accentColor
                      )}
                    >
                      <div className="flex items-start justify-between gap-3">
                        <div className="space-y-1">
                          <div className="flex items-center gap-2 flex-wrap">
                            <h3 className="text-base font-bold text-[#191c1d]">
                              {record.title}
                            </h3>
                            <span className={cn("px-2 py-0.5 rounded text-[11px] font-semibold border", record.categoryBadgeStyle)}>
                              {record.category}
                            </span>
                          </div>
                          <p className="text-xs text-[#7a7583] flex items-center gap-1.5">
                            <Building2 className="size-3 text-slate-400" />
                            <span>{record.facility}</span>
                          </p>
                        </div>

                        <div className="text-right space-y-1 shrink-0">
                          <div className="text-xs font-medium text-[#7a7583]">
                            {record.date}
                          </div>
                          {record.statusType === 'normal' ? (
                            <div className="text-xs font-semibold text-emerald-700 flex items-center gap-1 justify-end">
                              <CheckCircle2 className="size-3.5" />
                              <span>{record.status}</span>
                            </div>
                          ) : (
                            <div className="text-xs font-semibold text-[#ba1a1a] flex items-center gap-1 justify-end">
                              <AlertCircle className="size-3.5" />
                              <span>{record.status}</span>
                            </div>
                          )}
                        </div>
                      </div>

                      {/* Attachment Badges / Previews if present */}
                      {record.attachments.length > 0 && (
                        <div className="p-2.5 rounded-xl bg-slate-50 border border-slate-200/80 space-y-2">
                          <div className="text-[11px] font-bold text-slate-500 uppercase tracking-wider flex items-center gap-1">
                            <FileText className="size-3" />
                            <span>Attached Supporting Documents ({record.attachments.length})</span>
                          </div>
                          <div className="flex flex-wrap gap-2">
                            {record.attachments.map((att) => {
                              const attName = att.originalName || att.fileName;
                              const attSize = att.fileSize ? `${Math.round(att.fileSize / 1024)} KB` : '';
                              return (
                                <div
                                  key={att.id}
                                  className="inline-flex items-center gap-2 bg-white px-2.5 py-1 rounded-lg border border-slate-200 text-xs shadow-2xs"
                                >
                                  <FileText className="size-3.5 text-[#5b14b8] shrink-0" />
                                  <span className="font-medium text-[#191c1d] max-w-[180px] truncate" title={attName}>
                                    {attName}
                                  </span>
                                  {attSize && <span className="text-[10px] text-slate-400 font-mono">({attSize})</span>}
                                  <button
                                    type="button"
                                    onClick={() => handleOpenPreview(record.rawRecord, att)}
                                    className="ml-1 px-2 py-0.5 rounded bg-purple-50 hover:bg-purple-100 text-[#5b14b8] font-semibold text-[11px] flex items-center gap-1 cursor-pointer transition-colors"
                                    title="View authentic document preview"
                                  >
                                    <Eye className="size-3" />
                                    <span>Preview</span>
                                  </button>
                                </div>
                              );
                            })}
                          </div>
                        </div>
                      )}

                      {/* Bottom Card Footer: Badge on Left, Open Button on Right */}
                      <div className="pt-2 border-t border-slate-100 flex items-center justify-between">
                        {record.badgeType === 'verified' ? (
                          <span className="inline-flex items-center gap-1.5 px-2.5 py-0.5 rounded-full text-xs font-semibold bg-purple-50 text-[#5b14b8] border border-purple-200">
                            <Check className="size-3" />
                            <span>Verified</span>
                          </span>
                        ) : (
                          <span className="inline-flex items-center px-2.5 py-0.5 rounded-full text-xs font-semibold bg-slate-100 text-[#494552] border border-slate-200">
                            <span>Unverified</span>
                          </span>
                        )}

                        <div className="flex items-center gap-2">
                          {record.attachments.length > 0 && (
                            <button
                              type="button"
                              onClick={() => handleOpenPreview(record.rawRecord, record.attachments[0])}
                              className="h-8 px-3 rounded-full bg-purple-50 hover:bg-purple-100 text-xs font-semibold text-[#5b14b8] flex items-center gap-1.5 transition-colors focus:outline-none cursor-pointer"
                            >
                              <Eye className="size-3.5" />
                              <span>View Doc</span>
                            </button>
                          )}
                          <button
                            type="button"
                            onClick={() => navigate(record.actionUrl)}
                            className="h-8 px-4 rounded-full bg-slate-100 hover:bg-slate-200 text-xs font-semibold text-[#191c1d] flex items-center gap-1.5 transition-colors focus:outline-none cursor-pointer"
                          >
                            <span>Open</span>
                            <ArrowRight className="size-3.5 text-[#5b14b8]" />
                          </button>
                        </div>
                      </div>
                    </article>
                  ))
                ) : recordsError ? (
                  <div className="bg-white border border-rose-200 rounded-2xl p-10 text-center space-y-3">
                    <div className="size-12 rounded-full bg-rose-50 text-rose-600 mx-auto flex items-center justify-center">
                      <AlertCircle className="size-6" />
                    </div>
                    <h3 className="text-sm font-bold text-slate-900">Failed to Load Medical Records</h3>
                    <p className="text-xs text-rose-700 max-w-md mx-auto leading-relaxed">
                      {recordsError}
                    </p>
                    <button
                      type="button"
                      onClick={refetchRecords}
                      className="px-4 py-2 rounded-xl bg-[#28006d] text-white text-xs font-semibold hover:bg-[#3f1d8b] transition-colors inline-flex items-center gap-1.5 cursor-pointer"
                    >
                      <RotateCw className="size-3.5" />
                      <span>Retry Query</span>
                    </button>
                  </div>
                ) : (
                  <div className="bg-white border border-[#cbc4d4] rounded-2xl p-10 text-center space-y-3">
                    <div className="size-12 rounded-full bg-slate-100 text-slate-400 mx-auto flex items-center justify-center">
                      <Activity className="size-6" />
                    </div>
                    <h3 className="text-sm font-bold text-[#191c1d]">No Records Match Selected Category</h3>
                    <p className="text-xs text-[#7a7583] max-w-sm mx-auto">
                      No records found for this patient under the selected category filters, search terms, or date range.
                    </p>
                    {hasActiveFilters && (
                      <button
                        type="button"
                        onClick={handleClearFilters}
                        className="px-4 py-2 rounded-xl bg-[#28006d] text-white text-xs font-semibold hover:bg-[#3f1d8b] transition-colors inline-flex items-center gap-1.5 cursor-pointer"
                      >
                        <RotateCw className="size-3.5" />
                        <span>Reset All Filters</span>
                      </button>
                    )}
                  </div>
                )}
              </div>

              {/* Medical Records Pagination Controls */}
              {mappedRecords.length > RECORDS_PER_PAGE && (
                <nav
                  aria-label="Medical Records Pagination"
                  className="bg-white border border-[#cbc4d4] rounded-2xl px-5 py-3.5 shadow-sm flex flex-col sm:flex-row items-center justify-between gap-3 text-xs"
                >
                  <p className="text-[#494552] font-medium">
                    Showing{' '}
                    <span className="font-bold text-[#191c1d]">
                      {(safeRecordsPage - 1) * RECORDS_PER_PAGE + 1}
                    </span>{' '}
                    to{' '}
                    <span className="font-bold text-[#191c1d]">
                      {Math.min(safeRecordsPage * RECORDS_PER_PAGE, mappedRecords.length)}
                    </span>{' '}
                    of <span className="font-bold text-[#191c1d]">{mappedRecords.length}</span> records
                  </p>

                  <div className="flex items-center gap-2">
                    <button
                      type="button"
                      onClick={() => setRecordsPage((p) => Math.max(1, p - 1))}
                      disabled={safeRecordsPage <= 1}
                      className={cn(
                        'h-8 px-3 rounded-lg border text-xs font-semibold flex items-center gap-1 transition-colors',
                        safeRecordsPage <= 1
                          ? 'border-slate-200 text-slate-300 bg-slate-50 cursor-not-allowed'
                          : 'border-[#cbc4d4] text-[#191c1d] bg-white hover:bg-slate-50 cursor-pointer shadow-sm'
                      )}
                      aria-label="Previous records page"
                    >
                      <ChevronLeft className="size-3.5" aria-hidden="true" />
                      <span>Previous</span>
                    </button>

                    <div className="px-2.5 py-1 text-xs font-semibold text-[#191c1d] whitespace-nowrap">
                      Page <span className="text-[#5b14b8] font-bold">{safeRecordsPage}</span> of {totalRecordPages}
                    </div>

                    <button
                      type="button"
                      onClick={() => setRecordsPage((p) => Math.min(totalRecordPages, p + 1))}
                      disabled={safeRecordsPage >= totalRecordPages}
                      className={cn(
                        'h-8 px-3 rounded-lg border text-xs font-semibold flex items-center gap-1 transition-colors',
                        safeRecordsPage >= totalRecordPages
                          ? 'border-slate-200 text-slate-300 bg-slate-50 cursor-not-allowed'
                          : 'border-[#cbc4d4] text-[#191c1d] bg-white hover:bg-slate-50 cursor-pointer shadow-sm'
                      )}
                      aria-label="Next records page"
                    >
                      <span>Next</span>
                      <ChevronRight className="size-3.5" aria-hidden="true" />
                    </button>
                  </div>
                </nav>
              )}
            </div>

            {/* Right Column: Vitals & Medications (Span 3) */}
            <aside className="lg:col-span-3 space-y-5" aria-label="Clinical Metrics and Medications">
              {/* Latest Vitals Card */}
              <div className="bg-white border border-[#cbc4d4] rounded-2xl p-5 shadow-sm space-y-4">
                <div className="flex items-center justify-between">
                  <div className="flex items-center gap-2">
                    <Activity className="size-4 text-[#ba1a1a]" aria-hidden="true" />
                    <h2 className="text-sm font-bold text-[#191c1d]">Latest Vitals</h2>
                  </div>
                  <span className="text-[11px] text-[#7a7583]">
                    {latestVitals?.lastUpdated || 'No recent readings'}
                  </span>
                </div>

                <div className="space-y-2.5 pt-1">
                  <div className="grid grid-cols-2 gap-2">
                    <div className="p-3 rounded-xl bg-[#f8f9fa] border border-[#e1e3e4] space-y-1">
                      <div className="text-[11px] text-[#7a7583] font-medium leading-none">Blood Pressure</div>
                      <div className="text-base font-bold text-[#191c1d] pt-1">
                        {latestVitals?.bp || 'Unavailable'}
                      </div>
                      {latestVitals?.bp && (
                        <div className="text-[10px] text-[#7a7583]">
                          {latestVitals?.bpUnit || 'mmHg'}
                        </div>
                      )}
                    </div>

                    <div className="p-3 rounded-xl bg-[#f8f9fa] border border-[#e1e3e4] space-y-1">
                      <div className="text-[11px] text-[#7a7583] font-medium leading-none">Heart Rate</div>
                      <div className="text-base font-bold text-[#191c1d] pt-1">
                        {latestVitals?.hr || '—'}{' '}
                        <span className="text-xs font-normal text-[#7a7583]">
                          {latestVitals?.hrUnit || 'bpm'}
                        </span>
                      </div>
                    </div>
                  </div>

                  <div className="p-3 rounded-xl bg-[#f8f9fa] border border-[#e1e3e4] flex items-center justify-between">
                    <div>
                      <div className="text-[11px] text-[#7a7583] font-medium">SpO2</div>
                      <div className="text-base font-bold text-[#00838f]">
                        {latestVitals?.spo2 ? `${latestVitals.spo2}%` : '—'}
                      </div>
                    </div>
                    <TrendingUp className="size-4 text-emerald-600" />
                  </div>
                </div>

                {hasActiveSubject && (
                  <button
                    type="button"
                    onClick={() =>
                      navigate(resolveProfileRoute(activePatientId, activeFamilyMemberId, 'history'))
                    }
                    className="w-full py-2 rounded-lg bg-white border border-[#cbc4d4] text-xs font-semibold text-[#191c1d] hover:bg-slate-50 transition-colors shadow-sm focus:outline-none cursor-pointer"
                  >
                    View History
                  </button>
                )}
              </div>

              {/* Current Medications Card */}
              <div className="bg-white border border-[#cbc4d4] rounded-2xl p-5 shadow-sm space-y-4">
                <div className="flex items-center gap-2">
                  <Pill className="size-4 text-[#5b14b8]" aria-hidden="true" />
                  <h2 className="text-sm font-bold text-[#191c1d]">Current Medications</h2>
                </div>

                {paginatedMedications.length > 0 ? (
                  <div className="space-y-3">
                    {paginatedMedications.map((med) => (
                      <div
                        key={med.id}
                        className="p-3 rounded-xl bg-slate-50 border border-slate-200/80 space-y-1 text-xs"
                      >
                        <div className="flex items-center justify-between">
                          <span className="font-bold text-[#191c1d]">{med.medicine}</span>
                          <span
                            className={cn(
                              "text-[10px] font-semibold px-2 py-0.5 rounded-full",
                              med.statusType === 'active'
                                ? 'bg-emerald-100 text-emerald-800'
                                : 'bg-slate-200 text-slate-700'
                            )}
                          >
                            {med.status}
                          </span>
                        </div>
                        <div className="text-[#494552] text-[11px]">
                          <span>Dose: {med.dose}</span> • <span>Freq: {med.frequency}</span>
                        </div>
                      </div>
                    ))}
                  </div>
                ) : (
                  <div className="py-6 text-center text-slate-400 text-xs italic">
                    No active medications recorded for this patient.
                  </div>
                )}
              </div>
            </aside>
          </div>
        </>
      )}
    </div>
  );
};
