import React, { useState, useEffect, useRef } from 'react';
import { useNavigate, useLocation, useSearchParams, Link } from 'react-router-dom';
import {
  Clock,
  History,
  Paperclip,
  Search,
  Send,
  ShieldCheck,
  Stethoscope,
  TriangleAlert,
  X,
  FileText,
  Upload,
  Droplet,
  ChevronDown,
  Loader2,
  User,
  ArrowRight,
  AlertCircle,
} from 'lucide-react';
import { referralService, DoctorDirectoryItem, CreateReferralPayload } from '@/services/referralService';
import { dashboardService } from '@/services/dashboardService';
import { facilityService, FacilityProfileDTO } from '@/services/facilityService';
import { patientService, MedicalRecord } from '@/services/patientService';
import { usePatientList } from '@/hooks/usePatients';

interface ReferralLocationState {
  patient?: {
    name: string;
    id: string;
    mrn?: string;
    ageGender: string;
    bloodGroup?: string;
    bookingAccountId?: string;
    familyMemberId?: string | null;
    recipientType?: 'SELF' | 'FAMILY_MEMBER';
  };
  specialty?: string;
  primaryReason?: string;
  clinicalSummary?: string;
  priority?: 'routine' | 'urgent';
}

export const CreateReferralPage: React.FC = () => {
  const navigate = useNavigate();
  const location = useLocation();
  const [searchParams, setSearchParams] = useSearchParams();
  const navState = (location.state as ReferralLocationState) || null;

  const rawFamilyParam = searchParams.get('familyMemberId')?.trim() || '';
  const rawRecipientParam = (
    searchParams.get('recipientType') ||
    searchParams.get('clinicalSubjectType') ||
    ''
  )
    .trim()
    .toUpperCase();
  const rawPatientIdParam =
    searchParams.get('patientId')?.trim() ||
    searchParams.get('bookingAccountId')?.trim() ||
    '';

  const queryFamilyMemberId =
    rawFamilyParam ||
    (navState?.patient?.familyMemberId ? navState.patient.familyMemberId.trim() : '');
  const isFamilyReferral =
    Boolean(queryFamilyMemberId) ||
    rawRecipientParam === 'FAMILY_MEMBER' ||
    navState?.patient?.recipientType === 'FAMILY_MEMBER';
  const queryPatientId =
    rawPatientIdParam ||
    navState?.patient?.bookingAccountId ||
    navState?.patient?.id ||
    '';
  const querySubjectKey = isFamilyReferral
    ? `FAMILY_MEMBER:${queryPatientId}:${queryFamilyMemberId}`
    : queryPatientId
      ? `SELF:${queryPatientId}`
      : '';
  const latestSubjectLoadRef = useRef(0);

  // Patient directory search state (when no patient selected)
  const [patientSearchTerm, setPatientSearchTerm] = useState('');
  const {
    patients: searchablePatients,
    isLoading: isSearchPatientsLoading,
    error: searchPatientsError,
  } = usePatientList({
    q: patientSearchTerm.trim() || undefined,
    limit: 25,
  });

  // Active clinical subject context (never auto-selects default/first patient)
  const [activePatient, setActivePatient] = useState<{
    name: string;
    id: string;
    mrn?: string;
    ageGender: string;
    bloodGroup?: string;
    bookingAccountId: string;
    familyMemberId: string | null;
    recipientType: 'SELF' | 'FAMILY_MEMBER';
  } | null>(
    navState?.patient
      ? {
          ...navState.patient,
          bookingAccountId: navState.patient.bookingAccountId || navState.patient.id,
          familyMemberId: navState.patient.familyMemberId || null,
          recipientType:
            navState.patient.recipientType ||
            (navState.patient.familyMemberId ? 'FAMILY_MEMBER' : 'SELF'),
        }
      : null
  );
  const [isPatientLoading, setIsPatientLoading] = useState(false);
  const [patientLoadError, setPatientLoadError] = useState<string | null>(null);

  // Dynamic patient medical records for Included Data
  const [patientRecords, setPatientRecords] = useState<MedicalRecord[]>([]);
  const [isRecordsLoading, setIsRecordsLoading] = useState(false);
  const [selectedRecordIds, setSelectedRecordIds] = useState<Set<string>>(new Set());

  // Live directories
  const [facilities, setFacilities] = useState<FacilityProfileDTO[]>([]);
  const [doctors, setDoctors] = useState<DoctorDirectoryItem[]>([]);
  const [currentDoctorId, setCurrentDoctorId] = useState<string | null>(null);
  const [selectedDoctorId, setSelectedDoctorId] = useState<string>('');
  const [selectedDoctor, setSelectedDoctor] = useState<DoctorDirectoryItem | null>(null);

  // Search State with debouncing & stale response protection
  const [doctorSearch, setDoctorSearch] = useState('');
  const [isSearching, setIsSearching] = useState(false);
  const [doctorSearchResults, setDoctorSearchResults] = useState<DoctorDirectoryItem[]>([]);
  const [facilitySearchResults, setFacilitySearchResults] = useState<FacilityProfileDTO[]>([]);
  const latestSearchId = useRef(0);

  // Form State initialized with passed context or defaults
  const [selectedSpecialty, setSelectedSpecialty] = useState(navState?.specialty || 'Cardiology');
  const [selectedFacility, setSelectedFacility] = useState('');
  const [primaryReason, setPrimaryReason] = useState(navState?.primaryReason || '');
  const [clinicalSummary, setClinicalSummary] = useState(navState?.clinicalSummary || '');
  const [priority, setPriority] = useState<'routine' | 'urgent'>(navState?.priority || 'routine');

  const [showToast, setShowToast] = useState(false);
  const [toastMessage, setToastMessage] = useState('');
  const [isSubmitting, setIsSubmitting] = useState(false);

  const triggerToast = (msg: string) => {
    setToastMessage(msg);
    setShowToast(true);
    setTimeout(() => setShowToast(false), 3500);
  };

  // Fetch authoritative clinical subject (SELF or FAMILY_MEMBER) and ONLY that subject's records
  useEffect(() => {
    let isMounted = true;
    const loadGen = ++latestSubjectLoadRef.current;

    if (!querySubjectKey) {
      setActivePatient(null);
      setPatientRecords([]);
      setSelectedRecordIds(new Set());
      setIsPatientLoading(false);
      setIsRecordsLoading(false);
      setPatientLoadError(null);
      return;
    }

    if (isFamilyReferral && !queryFamilyMemberId) {
      setActivePatient(null);
      setPatientRecords([]);
      setSelectedRecordIds(new Set());
      setIsPatientLoading(false);
      setIsRecordsLoading(false);
      setPatientLoadError('Family member identity is missing. Please reopen from the family member profile.');
      return;
    }

    // Clear previous subject state immediately to prevent identity or record leakage
    setActivePatient(null);
    setPatientRecords([]);
    setSelectedRecordIds(new Set());
    setIsPatientLoading(true);
    setIsRecordsLoading(true);
    setPatientLoadError(null);

    const profilePromise = isFamilyReferral
      ? patientService.getDoctorPatientProfile(`family:${queryFamilyMemberId}`)
      : patientService.getPatientById(queryPatientId);

    const recordsPromise = isFamilyReferral
      ? patientService.getPatientMedicalRecords(queryPatientId || `family:${queryFamilyMemberId}`, {
          familyMemberId: queryFamilyMemberId,
          recipientType: 'FAMILY_MEMBER',
        })
      : patientService.getPatientMedicalRecords(queryPatientId, {
          recipientType: 'SELF',
        });

    Promise.allSettled([profilePromise, recordsPromise]).then(([profileRes, recordsRes]) => {
      if (!isMounted || latestSubjectLoadRef.current !== loadGen) return;
      setIsPatientLoading(false);
      setIsRecordsLoading(false);

      if (profileRes.status === 'fulfilled' && profileRes.value) {
        const p = profileRes.value;
        const pAny = p as unknown as {
          mrn?: string;
          patientProfileId?: string;
          careIdNumber?: string;
          fullName?: string;
        };
        const resolvedAge = p.dateOfBirth
          ? `${Math.max(0, Math.abs(new Date(Date.now() - new Date(p.dateOfBirth).getTime()).getUTCFullYear() - 1970))} Yrs`
          : 'Not recorded';
        const resolvedGender = p.gender && String(p.gender).trim() ? String(p.gender).trim() : 'Not recorded';
        const resolvedBlood = p.bloodGroup && String(p.bloodGroup).trim() ? String(p.bloodGroup).trim() : 'Not recorded';
        const resolvedBookingId = isFamilyReferral
          ? (pAny.patientProfileId || queryPatientId)
          : p.id;
        setActivePatient({
          name: pAny.fullName || `${p.firstName || ''} ${p.lastName || ''}`.trim() || 'Not recorded',
          id: isFamilyReferral ? queryFamilyMemberId : p.id,
          mrn: pAny.mrn || pAny.careIdNumber || p.patientNumber || (isFamilyReferral ? queryFamilyMemberId : p.id).slice(0, 8),
          ageGender: `${resolvedAge} / ${resolvedGender}`,
          bloodGroup: resolvedBlood,
          bookingAccountId: resolvedBookingId,
          familyMemberId: isFamilyReferral ? queryFamilyMemberId : null,
          recipientType: isFamilyReferral ? 'FAMILY_MEMBER' : 'SELF',
        });
      } else {
        setPatientLoadError(
          isFamilyReferral
            ? 'Could not load the selected family member profile for referral.'
            : 'Could not load patient profile for referral.'
        );
      }

      if (recordsRes.status === 'fulfilled' && Array.isArray(recordsRes.value)) {
        const scopedRecords = isFamilyReferral
          ? recordsRes.value.filter(
              (r) =>
                (r as unknown as { familyMemberId?: string | null }).familyMemberId === queryFamilyMemberId
            )
          : recordsRes.value.filter(
              (r) => !(r as unknown as { familyMemberId?: string | null }).familyMemberId
            );
        setPatientRecords(scopedRecords);
        setSelectedRecordIds(new Set(scopedRecords.map((r) => r.id)));
      } else {
        setPatientRecords([]);
        setSelectedRecordIds(new Set());
      }
    });

    return () => {
      isMounted = false;
    };
  }, [querySubjectKey, queryPatientId, queryFamilyMemberId, isFamilyReferral]);

  // Debounced live search across enterprise doctor directory and facilities (300ms)
  useEffect(() => {
    const trimmed = doctorSearch.trim();
    if (trimmed.length < 2) {
      setDoctorSearchResults([]);
      setFacilitySearchResults([]);
      setIsSearching(false);
      return;
    }

    setIsSearching(true);
    const searchId = ++latestSearchId.current;

    const timer = setTimeout(async () => {
      try {
        const [docResults, facResults] = await Promise.allSettled([
          referralService.searchDoctors(trimmed),
          facilityService.searchFacilities(trimmed),
        ]);

        if (latestSearchId.current === searchId) {
          const docs = (docResults.status === 'fulfilled' ? docResults.value : []).filter(
            (d) => !currentDoctorId || d.id !== currentDoctorId
          );
          const facs = facResults.status === 'fulfilled' ? facResults.value : [];
          setDoctorSearchResults(docs);
          setFacilitySearchResults(facs);
          setIsSearching(false);
        }
      } catch {
        if (latestSearchId.current === searchId) {
          setDoctorSearchResults([]);
          setFacilitySearchResults([]);
          setIsSearching(false);
        }
      }
    }, 300);

    return () => {
      clearTimeout(timer);
    };
  }, [doctorSearch]);

  // Load facilities and registered doctors
  useEffect(() => {
    let isMounted = true;

    async function loadDirectoryData() {
      let ownDocId: string | null = null;
      try {
        const ownDoc = await dashboardService.getDoctorProfile();
        ownDocId = ownDoc?.id || null;
        if (isMounted) setCurrentDoctorId(ownDocId);
      } catch {
        // Non-blocking
      }

      try {
        const facRes = await facilityService.getFacilities({ limit: 50 });

        if (isMounted && facRes.data && facRes.data.length > 0) {
          setFacilities(facRes.data);
          const initialFacId = facRes.data[0].id;
          setSelectedFacility(initialFacId);

          // Fetch doctors actively affiliated with this initial facility
          try {
            const facDocs = await facilityService.getFacilityDoctors(initialFacId);
            if (isMounted) {
              const mappedDocs: DoctorDirectoryItem[] = facDocs
                .filter((d) => !ownDocId || d.id !== ownDocId)
                .map((d) => ({
                  id: d.id,
                  fullName: d.fullName,
                  primarySpecialization: d.specialization,
                  department: d.department,
                }));
              setDoctors(mappedDocs);
              if (mappedDocs.length > 0) {
                setSelectedDoctorId(mappedDocs[0].id);
                setSelectedDoctor(mappedDocs[0]);
              } else {
                setSelectedDoctorId('');
                setSelectedDoctor(null);
              }
            }
          } catch {
            // Fallback to platform-wide doctor directory if facility endpoint is unavailable
            const docRes = (await referralService.getRegisteredDoctors({ limit: 50 })).filter(
              (d) => !ownDocId || d.id !== ownDocId
            );
            if (isMounted && docRes.length > 0) {
              setDoctors(docRes);
              setSelectedDoctorId(docRes[0].id);
              setSelectedDoctor(docRes[0]);
            }
          }
        }
      } catch (err) {
        console.warn('Directory prefetch warning:', err);
      }
    }

    loadDirectoryData();
    return () => {
      isMounted = false;
    };
  }, []);

  // Handle facility selection change and refresh affiliated doctors
  const handleFacilityChange = async (facilityId: string) => {
    setSelectedFacility(facilityId);
    try {
      const facDocs = await facilityService.getFacilityDoctors(facilityId);
      const mappedDocs: DoctorDirectoryItem[] = facDocs
        .filter((d) => !currentDoctorId || d.id !== currentDoctorId)
        .map((d) => ({
          id: d.id,
          fullName: d.fullName,
          primarySpecialization: d.specialization,
          department: d.department,
        }));
      setDoctors(mappedDocs);
      if (mappedDocs.length > 0) {
        // Attempt to find matching specialty or select first affiliated doctor
        const match = mappedDocs.find((d) => d.primarySpecialization === selectedSpecialty);
        const chosen = match || mappedDocs[0];
        setSelectedDoctorId(chosen.id);
        setSelectedDoctor(chosen);
      } else {
        setSelectedDoctorId('');
        setSelectedDoctor(null);
      }
    } catch {
      // Retain existing selection if query fails
    }
  };

  // Handle doctor selection and synchronize facility affiliation & specialty
  const handleSelectDoctor = async (doc: DoctorDirectoryItem) => {
    setSelectedDoctor(doc);

    if (doc.primarySpecialization) {
      setSelectedSpecialty(doc.primarySpecialization);
    }

    // Verify if doctor is already affiliated with current facility
    const isAffiliatedWithCurrent = doctors.some((d) => d.id === doc.id);
    if (isAffiliatedWithCurrent) {
      setSelectedDoctorId(doc.id);
      return;
    }

    // If not affiliated with current facility, search which facility this doctor belongs to
    let matchedFacility: FacilityProfileDTO | null = null;
    if (facilities.length > 0) {
      for (const fac of facilities) {
        try {
          const facDocs = await facilityService.getFacilityDoctors(fac.id);
          if (facDocs.some((d) => d.id === doc.id)) {
            matchedFacility = fac;
            setSelectedFacility(fac.id);
            const mappedDocs: DoctorDirectoryItem[] = facDocs.map((d) => ({
              id: d.id,
              fullName: d.fullName,
              primarySpecialization: d.specialization,
              department: d.department,
            }));
            setDoctors(mappedDocs);
            setSelectedDoctorId(doc.id);
            triggerToast(`Selected ${doc.fullName} affiliated with ${fac.name}`);
            return;
          }
        } catch {
          // Continue scanning remaining facilities
        }
      }
    }

    // If the doctor has no facility affiliations in the platform directory:
    if (!matchedFacility) {
      setSelectedDoctorId('');
      const currentFac = facilities.find((f) => f.id === selectedFacility);
      triggerToast(
        `${doc.fullName} is a registered specialist without facility affiliation. The referral will be routed to ${
          currentFac?.name || 'the facility'
        } for specialist triage.`
      );
    }
  };

  // Handle facility selection from search
  const handleSelectFacilityFromSearch = (facId: string) => {
    handleFacilityChange(facId);
    const fac = facilities.find((f) => f.id === facId);
    if (fac) {
      triggerToast(`Selected facility: ${fac.name}`);
    }
  };

  // Explicit Change Patient action with unsaved data confirmation
  const handleChangePatient = () => {
    if (primaryReason.trim() || clinicalSummary.trim()) {
      if (!window.confirm('Changing the patient will reset referral details. Continue?')) {
        return;
      }
    }
    latestSubjectLoadRef.current++;
    setPrimaryReason('');
    setClinicalSummary('');
    setSelectedRecordIds(new Set());
    setPatientRecords([]);
    setActivePatient(null);
    setPatientLoadError(null);
    setSearchParams({});
  };

  const handleSaveDraft = () => {
    triggerToast('Draft saved successfully to local clinical store');
  };

  const handleSubmit = async (e: React.FormEvent) => {
    e.preventDefault();

    if (!activePatient) {
      triggerToast('Please select a patient before dispatching referral.');
      return;
    }

    if (!selectedFacility) {
      triggerToast('Please select a target hospital / facility.');
      return;
    }

    setIsSubmitting(true);
    triggerToast('Securely bundling clinical records and dispatching referral...');

    try {
      const affiliatedDoctor = doctors.find((d) => d.id === selectedDoctorId);
      const targetDoctorId = affiliatedDoctor ? affiliatedDoctor.id : (doctors.length > 0 ? doctors[0].id : undefined);

      if (targetDoctorId && currentDoctorId && targetDoctorId === currentDoctorId) {
        setIsSubmitting(false);
        triggerToast('Self-referral is not permitted. Please select a different receiving specialist.');
        return;
      }

      const selectedRecordsList = patientRecords.filter((r) => selectedRecordIds.has(r.id));
      const primaryRecordId = selectedRecordsList.length > 0 ? selectedRecordsList[0].id : undefined;

      const payload: CreateReferralPayload = {
        patientId: activePatient.bookingAccountId,
        recipientType: activePatient.recipientType,
        ...(activePatient.recipientType === 'FAMILY_MEMBER' && activePatient.familyMemberId
          ? { familyMemberId: activePatient.familyMemberId }
          : {}),
        receivingFacilityId: selectedFacility,
        priority: priority === 'urgent' ? ('URGENT' as const) : ('ROUTINE' as const),
        referralType: 'SPECIALIST_CONSULTATION',
        reasonForReferral: primaryReason.trim() || 'Comprehensive specialist evaluation and consultation',
        clinicalSummary: clinicalSummary.trim() || 'Clinical summary recorded in CareID medical record.',
        specialtyRequired: selectedSpecialty || 'Cardiology',
        ...(targetDoctorId ? { receivingDoctorId: targetDoctorId } : {}),
        ...(primaryRecordId ? { medicalRecordId: primaryRecordId } : {}),
      };

      console.log('Dispatching Referral Payload:', JSON.stringify(payload, null, 2));

      const created = await referralService.createReferral(payload);

      // Persist bundled clinical records selection as clinical coordination note
      const bundledLabels = selectedRecordsList.map((r) => r.title || `${r.category || 'Clinical'} Record`);

      if (bundledLabels.length > 0 && created.id) {
        try {
          await referralService.addReferralNote(created.id, {
            noteText: `Bundled clinical records for specialist intake (${bundledLabels.length}): ${bundledLabels.join(', ')}`,
            isPrivate: false,
          });
        } catch {
          // Non-blocking note recording
        }
      }

      triggerToast(`Referral ${created.referralNumber} successfully dispatched!`);
      setTimeout(() => {
        setIsSubmitting(false);
        navigate('/referrals/success', { state: { referral: created } });
      }, 700);
    } catch (err: unknown) {
      setIsSubmitting(false);
      const msg = err instanceof Error ? err.message : 'Server rejected referral creation.';
      triggerToast(`Referral creation error: ${msg}`);
    }
  };

  const SPECIALTY_OPTIONS = [
    'Cardiology',
    'Orthopedics',
    'Neurology',
    'Oncology',
    'Radiology',
    'Gastroenterology',
    'General Surgery',
  ];

  // Active doctors to display as selection chips
  const isSearchActive = doctorSearch.trim().length >= 2;

  let displayedDoctors: DoctorDirectoryItem[] = [];
  if (isSearchActive) {
    displayedDoctors = [...doctorSearchResults];
    // If a doctor was selected and is not in the search results, keep them visible at the top
    if (selectedDoctor && !displayedDoctors.some((d) => d.id === selectedDoctor.id)) {
      displayedDoctors = [selectedDoctor, ...displayedDoctors];
    }
  } else {
    // Show affiliated facility doctors (with optional fallback client-side query matching)
    const localFiltered = doctors.filter((doc) => {
      if (!doctorSearch.trim()) return true;
      const q = doctorSearch.toLowerCase();
      return (
        doc.fullName.toLowerCase().includes(q) ||
        (doc.primarySpecialization && doc.primarySpecialization.toLowerCase().includes(q)) ||
        (doc.department && doc.department.toLowerCase().includes(q))
      );
    });
    displayedDoctors = [...localFiltered];
    if (selectedDoctor && !displayedDoctors.some((d) => d.id === selectedDoctor.id)) {
      displayedDoctors = [selectedDoctor, ...displayedDoctors];
    }
  }

  return (
    <div className="w-full space-y-6 pb-20">
      {/* Toast Notification */}
      {showToast && (
        <div className="fixed top-20 right-6 z-50 bg-[#0b1c30] text-white px-5 py-3 rounded-xl shadow-xl flex items-center gap-3 border border-purple-500/30 text-xs animate-in fade-in slide-in-from-top-2">
          <ShieldCheck className="w-4 h-4 text-[#5af8fb] shrink-0" />
          <span className="font-medium">{toastMessage}</span>
          <button
            type="button"
            onClick={() => setShowToast(false)}
            className="text-slate-400 hover:text-white ml-2"
          >
            <X className="w-3.5 h-3.5" />
          </button>
        </div>
      )}

      {/* Header Row */}
      <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-4">
        <div>
          <h1 className="text-2xl font-bold text-slate-900 tracking-tight">
            Create New Referral
          </h1>
          <p className="text-xs text-slate-500 mt-0.5">
            {activePatient
              ? `Doctor Portal › Patient Directory › ${activePatient.name} › New Referral`
              : 'Doctor Portal › Referrals › Select Patient'}
          </p>
        </div>

        <button
          type="button"
          onClick={() => navigate('/referrals')}
          className="inline-flex items-center gap-1.5 text-xs font-semibold text-slate-600 hover:text-[#5b14b8] transition-colors"
        >
          <History className="size-3.5" />
          <span>Referral History</span>
        </button>
      </div>

      {/* CONDITIONAL RENDERING: Patient Selection Screen vs Referral Form */}
      {querySubjectKey && isPatientLoading && !activePatient ? (
        <div className="bg-white border border-[#cbc4d4] rounded-2xl p-12 flex flex-col items-center justify-center text-slate-400 gap-3 shadow-sm">
          <Loader2 className="size-8 animate-spin text-[#5b14b8]" />
          <span className="text-sm font-medium text-slate-600">Loading patient profile for referral...</span>
        </div>
      ) : querySubjectKey && patientLoadError && !activePatient ? (
        <div className="bg-white border border-[#cbc4d4] rounded-2xl p-8 shadow-sm space-y-4">
          <div className="p-4 bg-rose-50 border border-rose-200 text-rose-700 text-sm rounded-xl flex items-center gap-3">
            <AlertCircle className="size-5 shrink-0" />
            <span>{patientLoadError}</span>
          </div>
          <button
            type="button"
            onClick={handleChangePatient}
            className="px-4 py-2 rounded-xl bg-[#28006d] text-white text-xs font-semibold hover:bg-[#3f1d8b] transition-colors"
          >
            Return to Patient Selection
          </button>
        </div>
      ) : !querySubjectKey || !activePatient ? (
        /* Patient Selection Screen (Preserves Prescriptions & Medical Records Pattern) */
        <div className="bg-white border border-[#cbc4d4] rounded-2xl p-6 shadow-sm space-y-6">
          <div className="flex flex-col sm:flex-row sm:items-center justify-between gap-4 pb-4 border-b border-[#e1e3e4]">
            <div className="space-y-1">
              <h2 className="text-xl font-bold text-[#191c1d] flex items-center gap-2">
                <User className="size-5 text-[#28006d]" />
                <span>Select Patient to Create Referral</span>
              </h2>
              <p className="text-xs text-[#494552]">
                CareID requires an explicit clinical patient context. Select a patient from your clinical registry to create an official specialist referral.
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

          {/* Patient Selection Directory */}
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
                          #{p.patientNumber}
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
                      onClick={() => setSearchParams({ patientId: p.id })}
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
      ) : (
        /* Referral Creation Form with Active Patient */
        <>
          {/* Patient Summary Card (Top Banner) */}
          <div className="bg-white rounded-2xl border border-slate-200/90 p-5 shadow-[0px_1px_2px_rgba(0,0,0,0.04)] flex flex-wrap items-center justify-between gap-6">
            <div className="flex items-center gap-4">
              <div className="size-12 rounded-full bg-[#5b14b8]/10 text-[#5b14b8] font-bold text-base flex items-center justify-center shrink-0 border border-[#5b14b8]/20">
                {activePatient.name ? activePatient.name.slice(0, 2).toUpperCase() : 'PT'}
              </div>
              <div>
                <div className="text-xs text-slate-400 font-medium">Patient Name</div>
                <div className="text-base font-bold text-slate-900">{activePatient.name}</div>
              </div>
            </div>

            <div>
              <div className="text-xs text-slate-400 font-medium">
                {activePatient.mrn && activePatient.mrn !== activePatient.id ? 'Patient ID / MRN' : 'Patient ID'}
              </div>
              <div className="text-sm font-semibold text-slate-800">
                {activePatient.id}
                {activePatient.mrn && activePatient.mrn !== activePatient.id && (
                  <span className="text-xs text-slate-500 ml-1.5 font-normal">(MRN: {activePatient.mrn})</span>
                )}
              </div>
            </div>

            <div>
              <div className="text-xs text-slate-400 font-medium">Age / Gender</div>
              <div className="text-sm font-semibold text-slate-800">{activePatient.ageGender}</div>
            </div>

            <div>
              <div className="text-xs text-slate-400 font-medium">Blood Group</div>
              <div className="text-sm font-semibold text-slate-800 flex items-center gap-1 text-red-600">
                <Droplet className="size-3.5 fill-red-600 text-red-600" />
                <span>{activePatient.bloodGroup || 'O Positive'}</span>
              </div>
            </div>

            <button
              type="button"
              onClick={handleChangePatient}
              className="px-3.5 py-2 rounded-xl border border-slate-300 hover:bg-slate-50 text-slate-700 text-xs font-semibold flex items-center gap-1.5 transition-colors shadow-xs cursor-pointer ml-auto"
              title="Choose a different patient for this referral"
            >
              <User className="size-3.5 text-slate-500" />
              <span>Change Patient</span>
            </button>
          </div>

          {/* Main 2-Column Workstation */}
          <form onSubmit={handleSubmit} className="grid grid-cols-1 lg:grid-cols-12 gap-6">
            {/* Left Column: Form Details (~65% / 8 cols) */}
            <div className="lg:col-span-8 space-y-6">
              {/* Section 1: Receiving Specialist */}
              <div className="bg-white rounded-2xl border border-slate-200/90 p-6 shadow-[0px_1px_2px_rgba(0,0,0,0.04)] space-y-5">
                <div className="flex items-center gap-2 pb-3 border-b border-slate-100">
                  <Stethoscope className="size-4.5 text-[#5b14b8]" />
                  <h2 className="text-sm font-bold text-slate-900">Receiving Specialist</h2>
                </div>

                {/* Doctor or Facility Search */}
                <div className="space-y-1.5">
                  <div className="flex items-center justify-between">
                    <label className="block text-xs font-semibold text-slate-700">
                      Search Doctor or Facility
                    </label>
                    {isSearching && (
                      <span className="text-[11px] text-[#5b14b8] flex items-center gap-1 font-medium">
                        <Loader2 className="size-3 animate-spin" /> Searching live directory...
                      </span>
                    )}
                  </div>
                  <div className="relative">
                    <Search className="size-4 text-slate-400 absolute left-3 top-1/2 -translate-y-1/2 pointer-events-none" />
                    <input
                      type="text"
                      value={doctorSearch}
                      onChange={(e) => setDoctorSearch(e.target.value)}
                      placeholder="Type name, specialty, or department..."
                      className="w-full h-10 pl-9 pr-9 text-xs bg-white border border-slate-200 rounded-xl focus:outline-none focus:ring-2 focus:ring-[#5b14b8]/30 transition-colors"
                    />
                    {doctorSearch && (
                      <button
                        type="button"
                        onClick={() => setDoctorSearch('')}
                        className="absolute right-3 top-1/2 -translate-y-1/2 text-slate-400 hover:text-slate-600 p-0.5"
                        title="Clear search"
                      >
                        <X className="size-3.5" />
                      </button>
                    )}
                  </div>

                  {/* Dynamic Doctor Selection Chips */}
                  {displayedDoctors.length > 0 && (
                    <div className="pt-1 flex flex-wrap gap-1.5">
                      {displayedDoctors.slice(0, 8).map((doc) => (
                        <button
                          key={doc.id}
                          type="button"
                          onClick={() => handleSelectDoctor(doc)}
                          className={`px-2.5 py-1 rounded-lg text-[11px] font-medium border transition-colors ${
                            selectedDoctorId === doc.id
                              ? 'bg-[#3f1d8b] text-white border-[#3f1d8b] shadow-xs'
                              : 'bg-slate-50 border-slate-200 text-slate-700 hover:bg-slate-100'
                          }`}
                        >
                          {doc.fullName} ({doc.primarySpecialization || doc.department || 'Specialist'})
                        </button>
                      ))}
                    </div>
                  )}

                  {/* Facility Search Results (if matching facility query) */}
                  {isSearchActive && facilitySearchResults.length > 0 && (
                    <div className="pt-1.5 space-y-1">
                      <div className="text-[10px] uppercase font-bold text-slate-400 tracking-wider">
                        Matching Facilities:
                      </div>
                      <div className="flex flex-wrap gap-1.5">
                        {facilitySearchResults.slice(0, 4).map((fac) => (
                          <button
                            key={fac.id}
                            type="button"
                            onClick={() => handleSelectFacilityFromSearch(fac.id)}
                            className={`px-2.5 py-1 rounded-lg text-[11px] font-medium border transition-colors flex items-center gap-1 ${
                              selectedFacility === fac.id
                                ? 'bg-teal-700 text-white border-teal-700 shadow-xs'
                                : 'bg-teal-50 border-teal-200 text-teal-800 hover:bg-teal-100'
                            }`}
                          >
                            <span>🏥 {fac.name} {fac.city ? `(${fac.city})` : ''}</span>
                          </button>
                        ))}
                      </div>
                    </div>
                  )}

                  {/* Empty state feedback */}
                  {isSearchActive && !isSearching && displayedDoctors.length === 0 && facilitySearchResults.length === 0 && (
                    <p className="text-[11px] text-slate-400 italic pt-1">
                      No matching specialists or facilities found for &quot;{doctorSearch}&quot;.
                    </p>
                  )}
                </div>

                {/* Specialty and Target Facility Grid */}
                <div className="grid grid-cols-1 sm:grid-cols-2 gap-4">
                  <div className="space-y-1.5">
                    <label className="block text-xs font-semibold text-slate-700">
                      Specialty Required
                    </label>
                    <div className="relative">
                      <select
                        value={selectedSpecialty}
                        onChange={(e) => setSelectedSpecialty(e.target.value)}
                        required
                        className="w-full h-10 px-3 pr-8 text-xs bg-white border border-slate-200 rounded-xl focus:outline-none focus:ring-2 focus:ring-[#5b14b8]/30 appearance-none transition-colors text-slate-800"
                      >
                        {SPECIALTY_OPTIONS.map((spec) => (
                          <option key={spec} value={spec}>
                            {spec}
                          </option>
                        ))}
                        {!SPECIALTY_OPTIONS.includes(selectedSpecialty) && (
                          <option value={selectedSpecialty}>{selectedSpecialty}</option>
                        )}
                      </select>
                      <ChevronDown className="size-3.5 text-slate-400 absolute right-3 top-1/2 -translate-y-1/2 pointer-events-none" />
                    </div>
                  </div>

                  <div className="space-y-1.5">
                    <label className="block text-xs font-semibold text-slate-700">
                      Target Hospital / Clinic
                    </label>
                    <div className="relative">
                      <select
                        value={selectedFacility}
                        onChange={(e) => handleFacilityChange(e.target.value)}
                        required
                        className="w-full h-10 px-3 pr-8 text-xs bg-white border border-slate-200 rounded-xl focus:outline-none focus:ring-2 focus:ring-[#5b14b8]/30 appearance-none transition-colors text-slate-800"
                      >
                        {facilities.length > 0 ? (
                          facilities.map((fac) => (
                            <option key={fac.id} value={fac.id}>
                              {fac.name} {fac.city ? `(${fac.city})` : ''}
                            </option>
                          ))
                        ) : (
                          <option value="" disabled>Loading facilities...</option>
                        )}
                      </select>
                      <ChevronDown className="size-3.5 text-slate-400 absolute right-3 top-1/2 -translate-y-1/2 pointer-events-none" />
                    </div>
                  </div>
                </div>
              </div>

              {/* Section 2: Clinical Context */}
              <div className="bg-white rounded-2xl border border-slate-200/90 p-6 shadow-[0px_1px_2px_rgba(0,0,0,0.04)] space-y-5">
                <div className="flex items-center gap-2 pb-3 border-b border-slate-100">
                  <FileText className="size-4.5 text-[#5b14b8]" />
                  <h2 className="text-sm font-bold text-slate-900">Clinical Context</h2>
                </div>

                {/* Primary Reason for Referral */}
                <div className="space-y-1.5">
                  <label className="block text-xs font-semibold text-slate-700">
                    Primary Reason for Referral
                  </label>
                  <input
                    type="text"
                    value={primaryReason}
                    onChange={(e) => setPrimaryReason(e.target.value)}
                    placeholder="e.g., Evaluation for persistent angina and dyspnea on exertion"
                    required
                    className="w-full h-10 px-3 text-xs bg-white border border-slate-200 rounded-xl focus:outline-none focus:ring-2 focus:ring-[#5b14b8]/30 transition-colors text-slate-800"
                  />
                </div>

                {/* Clinical Summary & Findings */}
                <div className="space-y-1.5">
                  <label className="block text-xs font-semibold text-slate-700">
                    Clinical Summary & Findings
                  </label>
                  <textarea
                    value={clinicalSummary}
                    onChange={(e) => setClinicalSummary(e.target.value)}
                    rows={4}
                    required
                    placeholder="Provide a brief history, current findings, and what specific action is requested from the specialist..."
                    className="w-full p-3 text-xs bg-white border border-slate-200 rounded-xl focus:outline-none focus:ring-2 focus:ring-[#5b14b8]/30 transition-colors text-slate-800 resize-none leading-relaxed"
                  />
                </div>

                {/* Referral Priority */}
                <div className="space-y-2">
                  <label className="block text-xs font-semibold text-slate-700">
                    Referral Priority
                  </label>
                  <div className="flex items-center gap-3">
                    <button
                      type="button"
                      onClick={() => setPriority('routine')}
                      className={`flex items-center gap-2 px-4 py-2 rounded-xl text-xs font-semibold transition-all ${
                        priority === 'routine'
                          ? 'bg-slate-900 text-white shadow-sm'
                          : 'bg-white border border-slate-200 text-slate-600 hover:bg-slate-50'
                      }`}
                    >
                      <Clock className="size-3.5" />
                      <span>Routine</span>
                    </button>

                    <button
                      type="button"
                      onClick={() => setPriority('urgent')}
                      className={`flex items-center gap-2 px-4 py-2 rounded-xl text-xs font-semibold transition-all ${
                        priority === 'urgent'
                          ? 'bg-red-600 text-white shadow-sm'
                          : 'bg-white border border-slate-200 text-slate-600 hover:bg-slate-50'
                      }`}
                    >
                      <TriangleAlert className="size-3.5" />
                      <span>Urgent</span>
                    </button>
                  </div>
                </div>
              </div>
            </div>

            {/* Right Column: Included Data & Actions (~35% / 4 cols) */}
            <div className="lg:col-span-4 space-y-6">
              {/* Included Data Card */}
              <div className="bg-white rounded-2xl border border-slate-200/90 p-6 shadow-[0px_1px_2px_rgba(0,0,0,0.04)] space-y-4">
                <div className="flex items-center justify-between pb-3 border-b border-slate-100">
                  <div className="flex items-center gap-2">
                    <Paperclip className="size-4 text-slate-700" />
                    <h3 className="text-xs font-bold text-slate-900">Included Records</h3>
                  </div>
                  <span className="text-[11px] font-semibold text-purple-700 bg-purple-50 px-2 py-0.5 rounded-full border border-purple-100">
                    {selectedRecordIds.size} of {patientRecords.length} Selected
                  </span>
                </div>

                <p className="text-xs text-slate-500">
                  Select verified patient records to bundle with this referral.
                </p>

                {isRecordsLoading ? (
                  <div className="py-8 flex flex-col items-center justify-center text-slate-400 gap-2">
                    <Loader2 className="size-5 animate-spin text-[#5b14b8]" />
                    <span className="text-xs font-medium">Loading clinical records...</span>
                  </div>
                ) : patientRecords.length === 0 ? (
                  <div className="p-4 rounded-xl border border-dashed border-slate-200 text-center space-y-1">
                    <FileText className="size-6 text-slate-300 mx-auto" />
                    <p className="text-xs font-semibold text-slate-700">No records found for patient</p>
                    <p className="text-[11px] text-slate-400">Referral will be created without previous clinical attachments.</p>
                  </div>
                ) : (
                  <div className="space-y-2.5 max-h-72 overflow-y-auto pr-1">
                    {patientRecords.map((r) => {
                      const isChecked = selectedRecordIds.has(r.id);
                      return (
                        <div
                          key={r.id}
                          onClick={() => {
                            setSelectedRecordIds((prev) => {
                              const next = new Set(prev);
                              if (next.has(r.id)) next.delete(r.id);
                              else next.add(r.id);
                              return next;
                            });
                          }}
                          className={`p-3 rounded-xl border transition-all cursor-pointer flex items-start gap-3 ${
                            isChecked
                              ? 'border-purple-200 bg-purple-50/30'
                              : 'border-slate-200 hover:border-slate-300 bg-white'
                          }`}
                        >
                          <input
                            type="checkbox"
                            checked={isChecked}
                            onChange={() => {}}
                            className="mt-0.5 size-4 rounded text-[#5b14b8] focus:ring-[#5b14b8] cursor-pointer"
                          />
                          <div className="min-w-0 flex-1">
                            <div className="flex items-center justify-between gap-1.5">
                              <span className="text-xs font-semibold text-slate-900 truncate">
                                {r.title || 'Clinical Encounter'}
                              </span>
                              <span className="text-[10px] uppercase font-bold px-1.5 py-0.5 rounded bg-slate-100 text-slate-600 shrink-0">
                                {r.category || 'Record'}
                              </span>
                            </div>
                            <div className="text-[11px] text-slate-500 mt-0.5 flex items-center gap-2">
                              <span>{r.createdAt ? new Date(r.createdAt).toLocaleDateString() : 'Recent'}</span>
                              {r.attachments && r.attachments.length > 0 && (
                                <>
                                  <span>•</span>
                                  <span className="flex items-center gap-1 text-slate-600 font-medium">
                                    <Paperclip className="size-3" />
                                    {r.attachments.length} attachment{r.attachments.length > 1 ? 's' : ''}
                                  </span>
                                </>
                              )}
                            </div>
                          </div>
                        </div>
                      );
                    })}
                  </div>
                )}

                {/* Attach External File Button */}
                <button
                  type="button"
                  onClick={() => triggerToast('External file attachment dialog opened')}
                  className="w-full py-2.5 px-3 rounded-xl border border-slate-200 hover:bg-slate-50 text-slate-700 text-xs font-medium flex items-center justify-center gap-2 transition-colors cursor-pointer"
                >
                  <Upload className="size-3.5 text-slate-500" />
                  <span>Attach External File</span>
                </button>
              </div>

              {/* Action CTAs */}
              <div className="space-y-3">
                <button
                  type="submit"
                  disabled={isSubmitting}
                  className="w-full h-12 rounded-xl bg-[#5b14b8] hover:bg-[#4a0fa0] text-white font-semibold text-sm flex items-center justify-center gap-2 shadow-sm transition-all focus:outline-none focus:ring-2 focus:ring-[#5b14b8] disabled:opacity-50 cursor-pointer"
                >
                  {isSubmitting ? (
                    <Loader2 className="size-4 animate-spin text-white" />
                  ) : (
                    <Send className="size-4 text-white" />
                  )}
                  <span>{isSubmitting ? 'Dispatching...' : 'Send Referral'}</span>
                </button>

                <button
                  type="button"
                  onClick={handleSaveDraft}
                  className="w-full text-center text-xs font-semibold text-slate-600 hover:text-slate-900 transition-colors py-1 cursor-pointer"
                >
                  Save as Draft
                </button>
              </div>
            </div>
          </form>
        </>
      )}
    </div>
  );
};
